import 'package:sqflite/sqflite.dart';

import 'format.dart';
import 'models.dart';
import 'repo.dart';

/// Documents: drafts, posting engine, stock effects and cancellation.
extension RepoDocuments on Repo {
  // ------------------------------------------------------------------ lists
  Future<List<DocumentHeader>> documents({
    required DocType type,
    String search = '',
    DocStatus? status,
    DateTime? from,
    DateTime? to,
    int limit = 300,
  }) async {
    final where = ['d.doc_type = ?'];
    final args = <Object?>[type.code];
    if (status != null) {
      where.add('d.status = ?');
      args.add(status.code);
    }
    if (from != null) {
      where.add('d.doc_date >= ?');
      args.add(fmtDbDate(from));
    }
    if (to != null) {
      where.add('d.doc_date <= ?');
      args.add(fmtDbDate(to));
    }
    if (search.trim().isNotEmpty) {
      where.add('(d.doc_no LIKE ? OR COALESCE(p.name, \'\') LIKE ? OR d.notes LIKE ?)');
      final s = '%${search.trim()}%';
      args.addAll([s, s, s]);
    }
    final rows = await db.rawQuery('''
      SELECT d.*, COALESCE(p.name, '') AS party_name,
             COALESCE(w.name, '') AS warehouse_name,
             COALESCE(w2.name, '') AS to_warehouse_name,
             (SELECT COUNT(*) FROM document_items di WHERE di.document_id = d.id) AS item_count
      FROM documents d
      LEFT JOIN parties p ON p.id = d.party_id AND d.party_type IS NOT NULL
      LEFT JOIN warehouses w ON w.id = d.warehouse_id
      LEFT JOIN warehouses w2 ON w2.id = d.to_warehouse_id
      WHERE ${where.join(' AND ')}
      ORDER BY d.doc_date DESC, d.id DESC LIMIT $limit
    ''', args);
    return rows.map(DocumentHeader.fromMap).toList();
  }

  Future<DocumentHeader?> document(int id) async {
    final rows = await db.rawQuery('''
      SELECT d.*, COALESCE(p.name, '') AS party_name,
             COALESCE(w.name, '') AS warehouse_name,
             COALESCE(w2.name, '') AS to_warehouse_name
      FROM documents d
      LEFT JOIN parties p ON p.id = d.party_id AND d.party_type IS NOT NULL
      LEFT JOIN warehouses w ON w.id = d.warehouse_id
      LEFT JOIN warehouses w2 ON w2.id = d.to_warehouse_id
      WHERE d.id = ?
    ''', [id]);
    return rows.isEmpty ? null : DocumentHeader.fromMap(rows.first);
  }

  Future<List<DocumentItem>> documentItems(int id) async {
    final rows = await db.rawQuery('''
      SELECT di.*, p.name AS product_name, p.code AS product_code, p.track_expiry,
             u.name AS unit_name, COALESCE(l.lot_number, '') AS lot_number
      FROM document_items di
      JOIN products p ON p.id = di.product_id
      JOIN units u ON u.id = di.unit_id
      LEFT JOIN lots l ON l.id = di.lot_id
      WHERE di.document_id = ?
      ORDER BY di.id
    ''', [id]);
    return rows.map(DocumentItem.fromMap).toList();
  }

  // ----------------------------------------------------------------- totals
  static int subtotalOf(List<DocumentItem> items) =>
      items.fold(0, (s, i) => s + i.gross);

  static int discountOf(List<DocumentItem> items) =>
      items.fold(0, (s, i) => s + i.discountAmount);

  static int taxOf(List<DocumentItem> items) =>
      items.fold(0, (s, i) => s + i.taxAmount);

  static int grandTotalOf(List<DocumentItem> items, {int additionalCosts = 0, int docDiscount = 0}) {
    final sub = subtotalOf(items);
    final disc = discountOf(items) + docDiscount;
    final tax = taxOf(items);
    return sub - disc + tax + additionalCosts;
  }

  // ------------------------------------------------------------------- save
  /// Creates or updates a draft document. Returns the document id.
  Future<int> saveDocument({
    int? id,
    required DocType type,
    required DateTime date,
    int? partyId,
    required int warehouseId,
    int? toWarehouseId,
    String notes = '',
    String paymentMethod = 'cash',
    String supplierInvoiceNo = '',
    required List<DocumentItem> items,
    int additionalCosts = 0,
    int docDiscount = 0,
    int paidAmount = 0,
    int? cashAccountId,
    bool post = false,
  }) async {
    return tx((t) async {
      if (type.affectsStock && items.isEmpty) {
        throw const ValidationException('أضف بنداً واحداً على الأقل');
      }
      if (type.partyType != null && (partyId ?? 0) == 0) {
        throw ValidationException('اختر ${type.partyType == 'customer' ? 'العميل' : 'المورد'}');
      }
      if (type.isTransfer && (toWarehouseId ?? 0) == 0) {
        throw const ValidationException('اختر مخزن الوجهة');
      }
      if (type.isTransfer && toWarehouseId == warehouseId) {
        throw const ValidationException('مخزن المصدر والوجهة لا يمكن أن يكونا نفس المخزن');
      }
      for (final it in items) {
        if (it.productId == 0) throw const ValidationException('اختر الصنف في كل بند');
        if (it.qty < 0) throw const ValidationException('الكمية لا يمكن أن تكون سالبة');
        if (it.unitPrice < 0) throw const ValidationException('السعر لا يمكن أن يكون سالباً');
        it.recalc();
      }

      final sub = subtotalOf(items);
      final disc = discountOf(items) + docDiscount;
      final tax = taxOf(items);
      final grand = sub - disc + tax + additionalCosts;
      if (grand < 0) throw const ValidationException('إجمالي الفاتورة لا يمكن أن يكون سالباً');

      int docId;
      if (id == null) {
        final no = await nextNo(t, type.code);
        docId = await t.insert('documents', {
          'doc_type': type.code,
          'doc_no': no,
          'doc_date': fmtDbDate(date),
          'party_type': type.partyType,
          'party_id': partyId,
          'warehouse_id': warehouseId,
          'to_warehouse_id': toWarehouseId,
          'status': 'draft',
          'subtotal': sub,
          'discount_total': disc,
          'tax_total': tax,
          'additional_costs': additionalCosts,
          'grand_total': grand,
          'paid_total': 0,
          'payment_method': paymentMethod,
          'notes': notes,
          'supplier_invoice_no': supplierInvoiceNo,
          'created_at': DateTime.now().toIso8601String(),
        });
      } else {
        final existing = await t.query('documents', where: 'id = ?', whereArgs: [id]);
        if (existing.isEmpty) throw const ValidationException('المستند غير موجود');
        if (existing.first['status'] != 'draft') {
          throw const ValidationException('لا يمكن تعديل مستند مرحّل أو ملغي');
        }
        docId = id;
        await t.update(
          'documents',
          {
            'doc_date': fmtDbDate(date),
            'party_type': type.partyType,
            'party_id': partyId,
            'warehouse_id': warehouseId,
            'to_warehouse_id': toWarehouseId,
            'subtotal': sub,
            'discount_total': disc,
            'tax_total': tax,
            'additional_costs': additionalCosts,
            'grand_total': grand,
            'payment_method': paymentMethod,
            'notes': notes,
            'supplier_invoice_no': supplierInvoiceNo,
          },
          where: 'id = ?',
          whereArgs: [docId],
        );
        await t.delete('document_items', where: 'document_id = ?', whereArgs: [docId]);
      }

      for (final it in items) {
        await t.insert('document_items', {
          ...it.toMap(),
          'id': null,
          'document_id': docId,
        });
      }
      await audit(t, 'document', docId, id == null ? 'create' : 'update',
          newValues: '${type.label} ${grand / 100}');

      if (post) {
        await _post(t, docId, paidAmount: paidAmount, cashAccountId: cashAccountId);
      }
      return docId;
    });
  }

  Future<void> postDocument(int id, {int paidAmount = 0, int? cashAccountId}) async {
    await tx((t) => _post(t, id, paidAmount: paidAmount, cashAccountId: cashAccountId));
  }

  // --------------------------------------------------------------- posting
  Future<void> _post(Transaction t, int docId, {int paidAmount = 0, int? cashAccountId}) async {
    final rows = await t.query('documents', where: 'id = ?', whereArgs: [docId]);
    if (rows.isEmpty) throw const ValidationException('المستند غير موجود');
    final doc = rows.first;
    if (doc['status'] != 'draft') {
      throw const ValidationException('هذا المستند مرحّل بالفعل');
    }
    final type = DocTypeX.fromCode(doc['doc_type'] as String);
    final items = await t.query('document_items', where: 'document_id = ?', whereArgs: [docId]);
    if (items.isEmpty && type.affectsStock) {
      throw const ValidationException('لا يمكن ترحيل مستند بدون بنود');
    }
    final st = await _settingsIn(t);
    final date = parseDbDate(doc['doc_date'] as String?);
    final wh = doc['warehouse_id'] as int;

    if (type.affectsStock) {
      if (type.isStockOut) {
        // Validate availability first so a failure leaves nothing behind.
        for (final it in items) {
          final productId = it['product_id'] as int;
          final qtyBase = (it['qty_base'] as num).toDouble();
          final lotId = it['lot_id'] as int?;
          final available = await _available(t, wh, productId, lotId: lotId);
          if (!st.allowNegativeStock && available + 0.0001 < qtyBase) {
            final name = await _productName(t, productId);
            throw ValidationException(
              'الكمية غير كافية للصنف "$name": المتاح ${fmtQty(available)} والمطلوب ${fmtQty(qtyBase)}',
            );
          }
        }
      }
      if (type.isTransfer) {
        final toWh = doc['to_warehouse_id'] as int?;
        if (toWh == null) throw const ValidationException('مخزن الوجهة مطلوب');
      }

      for (final it in items) {
        final productId = it['product_id'] as int;
        final qtyBase = (it['qty_base'] as num).toDouble();
        final lotId = it['lot_id'] as int?;
        final prod = await _productIn(t, productId);
        final costPerBase = type.isStockIn
            ? _costPerBase(it, type)
            : (prod?.avgCost ?? 0);
        if (type.isStockOut) {
          final taken = await _take(
            t,
            warehouseId: wh,
            productId: productId,
            lotId: lotId,
            qtyBase: qtyBase,
            trackExpiry: prod?.trackExpiry ?? false,
            date: date,
            movementType: type == DocType.salesInvoice ? 'SalesOut' : 'PurchaseReturn',
            docId: docId,
            unitCost: costPerBase,
          );
          await t.update(
            'document_items',
            {'unit_cost_at_posting': costPerBase},
            where: 'id = ?',
            whereArgs: [it['id']],
          );
          if (taken < qtyBase - 0.0001 && !st.allowNegativeStock) {
            throw const ValidationException('تعذر صرف الكمية المطلوبة من المخزون');
          }
        } else if (type.isStockIn) {
          await _add(
            t,
            warehouseId: wh,
            productId: productId,
            lotId: lotId,
            qtyBase: qtyBase,
            date: date,
            movementType: type == DocType.purchaseInvoice ? 'PurchaseIn' : 'SalesReturn',
            docId: docId,
            unitCost: costPerBase,
          );
          if (type == DocType.purchaseInvoice) {
            await _updateAvgCost(t, productId, qtyBase, costPerBase);
          }
          await t.update(
            'document_items',
            {'unit_cost_at_posting': costPerBase},
            where: 'id = ?',
            whereArgs: [it['id']],
          );
        } else if (type.isTransfer) {
          final toWh = doc['to_warehouse_id'] as int;
          final moves = await _takeDetailed(
            t,
            warehouseId: wh,
            productId: productId,
            lotId: lotId,
            qtyBase: qtyBase,
            trackExpiry: prod?.trackExpiry ?? false,
            date: date,
            movementType: 'TransferOut',
            docId: docId,
            unitCost: prod?.avgCost ?? 0,
          );
          for (final m in moves) {
            await _add(
              t,
              warehouseId: toWh,
              productId: productId,
              lotId: m.lotId,
              qtyBase: m.qty,
              date: date,
              movementType: 'TransferIn',
              docId: docId,
              unitCost: prod?.avgCost ?? 0,
            );
          }
        } else if (type.isAdjustment) {
          final systemQty = await _available(t, wh, productId);
          final counted = qtyBase;
          final diff = counted - systemQty;
          if (diff > 0.0001) {
            await _add(
              t,
              warehouseId: wh,
              productId: productId,
              lotId: lotId,
              qtyBase: diff,
              date: date,
              movementType: 'AdjustIn',
              docId: docId,
              unitCost: prod?.avgCost ?? 0,
              notes: 'تسوية جرد زيادة',
            );
          } else if (diff < -0.0001) {
            await _take(
              t,
              warehouseId: wh,
              productId: productId,
              lotId: lotId,
              qtyBase: -diff,
              trackExpiry: false,
              date: date,
              movementType: 'AdjustOut',
              docId: docId,
              unitCost: prod?.avgCost ?? 0,
              notes: 'تسوية جرد عجز',
            );
          }
        }
      }
    }

    // Paid amount for invoices creates a real receipt / payment voucher.
    if (paidAmount > 0 && type.allowsPayment) {
      final grand = (doc['grand_total'] as num).toInt();
      if (paidAmount > grand) {
        throw const ValidationException('المبلغ المدفوع أكبر من إجمالي الفاتورة');
      }
      final direction = type == DocType.salesInvoice ? 'receipt' : 'payment';
      final accounts = await t.query('cash_accounts', where: 'is_active = 1', orderBy: 'id', limit: 1);
      final accountId = cashAccountId ?? (accounts.isNotEmpty ? accounts.first['id'] as int : 1);
      final no = await nextNo(t, direction == 'receipt' ? 'RC' : 'PY');
      final payId = await t.insert('payments', {
        'payment_no': no,
        'payment_date': fmtDbDate(date),
        'direction': direction,
        'party_type': type.partyType,
        'party_id': doc['party_id'],
        'cash_account_id': accountId,
        'method': doc['payment_method'] ?? 'cash',
        'amount': paidAmount,
        'reference_no': '',
        'notes': 'دفعة على ${doc['doc_no']}',
        'status': 'posted',
        'created_at': DateTime.now().toIso8601String(),
        'posted_at': DateTime.now().toIso8601String(),
      });
      await t.insert('payment_allocations', {
        'payment_id': payId,
        'document_id': docId,
        'allocated_amount': paidAmount,
      });
      await t.update('documents', {'paid_total': paidAmount}, where: 'id = ?', whereArgs: [docId]);
    }

    await t.update(
      'documents',
      {'status': 'posted', 'posted_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [docId],
    );
    await audit(t, 'document', docId, 'post', newValues: type.label);
  }

  int _costPerBase(Map<String, Object?> item, DocType type) {
    final unitPrice = (item['unit_price'] as num).toInt();
    final factor = (item['factor_to_base'] as num).toDouble();
    final discount = (item['discount_amount'] as num).toInt();
    final qty = (item['qty'] as num).toDouble();
    if (qty <= 0) return 0;
    final netPerUnit = unitPrice - (discount / qty).round();
    if (factor <= 0) return netPerUnit;
    return (netPerUnit / factor).round();
  }


  Future<AppSettings> _settingsIn(DatabaseExecutor ex) async {
    final rows = await ex.query('settings', where: 'id = 1');
    return rows.isEmpty ? AppSettings() : AppSettings.fromMap(rows.first);
  }

  Future<Product?> _productIn(DatabaseExecutor ex, int id) async {
    final rows = await ex.query('products', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  Future<String> _productName(DatabaseExecutor ex, int id) async {
    final r = await ex.query('products', columns: ['name'], where: 'id = ?', whereArgs: [id]);
    return r.isEmpty ? '' : (r.first['name'] as String? ?? '');
  }

  Future<double> _available(DatabaseExecutor ex, int warehouseId, int productId, {int? lotId}) async {
    final rows = await ex.rawQuery(
      'SELECT COALESCE(SUM(qty_base),0) AS q FROM stock_balances '
      'WHERE warehouse_id = ? AND product_id = ? ${lotId != null ? 'AND lot_id = ?' : ''}',
      [warehouseId, productId, if (lotId != null) lotId],
    );
    return ((rows.first['q'] as num?) ?? 0).toDouble();
  }

  Future<double> _totalOnHand(DatabaseExecutor ex, int productId) async {
    final rows = await ex.rawQuery(
      'SELECT COALESCE(SUM(qty_base),0) AS q FROM stock_balances WHERE product_id = ?',
      [productId],
    );
    return ((rows.first['q'] as num?) ?? 0).toDouble();
  }

  Future<void> _updateAvgCost(DatabaseExecutor ex, int productId, double qtyIn, int costPerBase) async {
    final rows = await ex.query('products', columns: ['avg_cost'], where: 'id = ?', whereArgs: [productId]);
    final oldAvg = ((rows.first['avg_cost'] as num?) ?? 0).toDouble();
    final onHandBefore = await _totalOnHand(ex, productId) - qtyIn;
    if (onHandBefore <= 0.0001) {
      await ex.update('products', {'avg_cost': costPerBase}, where: 'id = ?', whereArgs: [productId]);
      return;
    }
    final newAvg = ((onHandBefore * oldAvg) + (qtyIn * costPerBase)) / (onHandBefore + qtyIn);
    await ex.update('products', {'avg_cost': newAvg.round()}, where: 'id = ?', whereArgs: [productId]);
  }

  Future<void> _add(
    DatabaseExecutor ex, {
    required int warehouseId,
    required int productId,
    int? lotId,
    required double qtyBase,
    required DateTime date,
    required String movementType,
    int? docId,
    int unitCost = 0,
    String notes = '',
  }) async {
    final existing = await ex.query(
      'stock_balances',
      where: 'warehouse_id = ? AND product_id = ? AND ${lotId == null ? 'lot_id IS NULL' : 'lot_id = ?'}',
      whereArgs: [warehouseId, productId, if (lotId != null) lotId],
    );
    if (existing.isEmpty) {
      await ex.insert('stock_balances', {
        'warehouse_id': warehouseId,
        'product_id': productId,
        'lot_id': lotId,
        'qty_base': qtyBase,
      });
    } else {
      final current = (existing.first['qty_base'] as num).toDouble();
      await ex.update(
        'stock_balances',
        {'qty_base': current + qtyBase},
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
    }
    final after = await _available(ex, warehouseId, productId);
    await ex.insert('stock_movements', {
      'movement_date': fmtDbDate(date),
      'movement_type': movementType,
      'document_id': docId,
      'product_id': productId,
      'warehouse_id': warehouseId,
      'lot_id': lotId,
      'qty_in': qtyBase,
      'qty_out': 0,
      'balance_after': after,
      'unit_cost': unitCost,
      'notes': notes,
    });
  }

  Future<List<_Alloc>> _takeDetailed(
    DatabaseExecutor ex, {
    required int warehouseId,
    required int productId,
    int? lotId,
    required double qtyBase,
    required bool trackExpiry,
    required DateTime date,
    required String movementType,
    int? docId,
    int unitCost = 0,
    String notes = '',
  }) async {
    final allocations = <_Alloc>[];
    var remaining = qtyBase;
    if (lotId != null) {
      final taken = await _takeFromRow(ex, warehouseId, productId, lotId, remaining);
      if (taken > 0) {
        allocations.add(_Alloc(lotId, taken));
        remaining -= taken;
      }
    } else if (trackExpiry) {
      final lots = await ex.rawQuery('''
        SELECT sb.lot_id, sb.qty_base, l.expiry_date FROM stock_balances sb
        LEFT JOIN lots l ON l.id = sb.lot_id
        WHERE sb.warehouse_id = ? AND sb.product_id = ? AND sb.qty_base > 0
        ORDER BY CASE WHEN l.expiry_date IS NULL THEN 1 ELSE 0 END, l.expiry_date ASC, sb.id ASC
      ''', [warehouseId, productId]);
      for (final row in lots) {
        if (remaining <= 0.0001) break;
        final rowQty = (row['qty_base'] as num).toDouble();
        final take = rowQty < remaining ? rowQty : remaining;
        final taken = await _takeFromRow(ex, warehouseId, productId, row['lot_id'] as int?, take);
        if (taken > 0) {
          allocations.add(_Alloc(row['lot_id'] as int?, taken));
          remaining -= taken;
        }
      }
    } else {
      final taken = await _takeFromRow(ex, warehouseId, productId, null, remaining);
      if (taken > 0) {
        allocations.add(_Alloc(null, taken));
        remaining -= taken;
      }
    }
    for (final a in allocations) {
      final after = await _available(ex, warehouseId, productId);
      await ex.insert('stock_movements', {
        'movement_date': fmtDbDate(date),
        'movement_type': movementType,
        'document_id': docId,
        'product_id': productId,
        'warehouse_id': warehouseId,
        'lot_id': a.lotId,
        'qty_in': 0,
        'qty_out': a.qty,
        'balance_after': after,
        'unit_cost': unitCost,
        'notes': notes,
      });
    }
    return allocations;
  }

  Future<double> _takeFromRow(
    DatabaseExecutor ex,
    int warehouseId,
    int productId,
    int? lotId,
    double qty,
  ) async {
    final rows = await ex.query(
      'stock_balances',
      where: 'warehouse_id = ? AND product_id = ? AND ${lotId == null ? 'lot_id IS NULL' : 'lot_id = ?'}',
      whereArgs: [warehouseId, productId, if (lotId != null) lotId],
    );
    if (rows.isEmpty) return 0;
    final current = (rows.first['qty_base'] as num).toDouble();
    final take = current < qty ? current : qty;
    if (take <= 0) return 0;
    await ex.update(
      'stock_balances',
      {'qty_base': current - take},
      where: 'id = ?',
      whereArgs: [rows.first['id']],
    );
    return take;
  }

  Future<double> _take(
    DatabaseExecutor ex, {
    required int warehouseId,
    required int productId,
    int? lotId,
    required double qtyBase,
    required bool trackExpiry,
    required DateTime date,
    required String movementType,
    int? docId,
    int unitCost = 0,
    String notes = '',
  }) async {
    final allocations = await _takeDetailed(
      ex,
      warehouseId: warehouseId,
      productId: productId,
      lotId: lotId,
      qtyBase: qtyBase,
      trackExpiry: trackExpiry,
      date: date,
      movementType: movementType,
      docId: docId,
      unitCost: unitCost,
      notes: notes,
    );
    return allocations.fold<double>(0, (s, a) => s + a.qty);
  }

  // ------------------------------------------------------------- cancelling
  Future<void> cancelDocument(int id, {String reason = ''}) async {
    await tx((t) async {
      final rows = await t.query('documents', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) throw const ValidationException('المستند غير موجود');
      final doc = rows.first;
      if (doc['status'] != 'posted') {
        throw const ValidationException('لا يمكن إلغاء مستند غير مرحّل');
      }
      final paid = (doc['paid_total'] as num).toInt();
      if (paid > 0) {
        throw const ValidationException(
          'المستند عليه دفعات مسجلة. الغِ سندات القبض/الصرف المرتبطة به أولاً ثم أعد المحاولة.',
        );
      }
      final type = DocTypeX.fromCode(doc['doc_type'] as String);
      final date = DateTime.now();
      if (type.affectsStock) {
        final moves = await t.query('stock_movements', where: 'document_id = ?', whereArgs: [id]);
        for (final m in moves) {
          final qtyIn = (m['qty_in'] as num).toDouble();
          final qtyOut = (m['qty_out'] as num).toDouble();
          final wh = m['warehouse_id'] as int;
          final productId = m['product_id'] as int;
          final lotId = m['lot_id'] as int?;
          if (qtyIn > 0) {
            await _take(
              t,
              warehouseId: wh,
              productId: productId,
              lotId: lotId,
              qtyBase: qtyIn,
              trackExpiry: false,
              date: date,
              movementType: 'Reversal',
              docId: id,
              unitCost: (m['unit_cost'] as num?)?.toInt() ?? 0,
              notes: 'إلغاء ${doc['doc_no']}',
            );
          } else if (qtyOut > 0) {
            await _add(
              t,
              warehouseId: wh,
              productId: productId,
              lotId: lotId,
              qtyBase: qtyOut,
              date: date,
              movementType: 'Reversal',
              docId: id,
              unitCost: (m['unit_cost'] as num?)?.toInt() ?? 0,
              notes: 'إلغاء ${doc['doc_no']}',
            );
          }
        }
      }
      await t.update(
        'documents',
        {'status': 'cancelled', 'cancelled_at': DateTime.now().toIso8601String()},
        where: 'id = ?',
        whereArgs: [id],
      );
      await audit(t, 'document', id, 'cancel', reason: reason);
    });
  }

  Future<void> deleteDraft(int id) async {
    await tx((t) async {
      final rows = await t.query('documents', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) return;
      if (rows.first['status'] != 'draft') {
        throw const ValidationException('لا يمكن حذف مستند مرحّل. استخدم الإلغاء.');
      }
      await t.delete('document_items', where: 'document_id = ?', whereArgs: [id]);
      await t.delete('documents', where: 'id = ?', whereArgs: [id]);
      await audit(t, 'document', id, 'delete');
    });
  }

  Future<int> countDocuments(DocType type) async {
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM documents WHERE doc_type = ? AND status = \'posted\'',
      [type.code],
    );
    return (rows.first['c'] as int?) ?? 0;
  }
}

class _Alloc {
  final int? lotId;
  final double qty;
  _Alloc(this.lotId, this.qty);
}
