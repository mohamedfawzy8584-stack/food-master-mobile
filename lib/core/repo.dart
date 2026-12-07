import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// Core repository: connection, transactions, settings and master data.
class Repo {
  final Database db;
  Repo(this.db);

  Future<T> tx<T>(Future<T> Function(Transaction t) action) =>
      db.transaction<T>(action);

  Future<List<Map<String, Object?>>> raw(String sql, [List<Object?> args = const []]) =>
      db.rawQuery(sql, args);

  Future<Map<String, Object?>?> rawOne(String sql, [List<Object?> args = const []]) async {
    final rows = await db.rawQuery(sql, args);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> audit(
    DatabaseExecutor ex,
    String entityType,
    int? entityId,
    String action, {
    String? oldValues,
    String? newValues,
    String reason = '',
  }) async {
    await ex.insert('audit_log', {
      'action_date': DateTime.now().toIso8601String(),
      'entity_type': entityType,
      'entity_id': entityId,
      'action': action,
      'old_values': oldValues,
      'new_values': newValues,
      'reason': reason,
    });
  }

  /// Returns the next document number for [code] and advances the sequence.
  Future<String> nextNo(DatabaseExecutor ex, String code) async {
    final rows = await ex.query('number_sequences', where: 'doc_type = ?', whereArgs: [code]);
    if (rows.isEmpty) {
      await ex.insert('number_sequences', {
        'doc_type': code,
        'prefix': code,
        'next_number': 2,
        'padding': 5,
      });
      return '$code-00001';
    }
    final row = rows.first;
    final prefix = (row['prefix'] as String?) ?? code;
    final next = (row['next_number'] as int?) ?? 1;
    final pad = (row['padding'] as int?) ?? 5;
    await ex.update(
      'number_sequences',
      {'next_number': next + 1},
      where: 'id = ?',
      whereArgs: [row['id']],
    );
    return '$prefix-${next.toString().padLeft(pad, '0')}';
  }

  // ---------------------------------------------------------------- settings
  Future<AppSettings> settings() async {
    final rows = await db.query('settings', where: 'id = 1');
    if (rows.isEmpty) return AppSettings();
    return AppSettings.fromMap(rows.first);
  }

  Future<void> saveSettings(AppSettings s) async {
    await db.insert('settings', s.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    await audit(db, 'settings', 1, 'update');
  }

  // -------------------------------------------------------------- warehouses
  Future<List<Warehouse>> warehouses({bool activeOnly = true}) async {
    final rows = await db.query(
      'warehouses',
      where: activeOnly ? 'is_active = 1' : null,
      orderBy: 'id',
    );
    return rows.map(Warehouse.fromMap).toList();
  }

  Future<int> saveWarehouse(Warehouse w) async {
    if (w.id == null) {
      final id = await db.insert('warehouses', {
        ...w.toMap(),
        'created_at': DateTime.now().toIso8601String(),
      });
      await audit(db, 'warehouse', id, 'create');
      return id;
    }
    await db.update('warehouses', w.toMap(), where: 'id = ?', whereArgs: [w.id]);
    await audit(db, 'warehouse', w.id, 'update');
    return w.id!;
  }

  // -------------------------------------------------------------- categories
  Future<List<Category>> categories() async {
    final rows = await db.query('categories', orderBy: 'name');
    return rows.map(Category.fromMap).toList();
  }

  Future<int> saveCategory(Category c) async {
    if (c.id == null) {
      final id = await db.insert('categories', c.toMap());
      await audit(db, 'category', id, 'create');
      return id;
    }
    await db.update('categories', c.toMap(), where: 'id = ?', whereArgs: [c.id]);
    return c.id!;
  }

  Future<void> deleteCategory(int id) async {
    await db.update('products', {'category_id': null}, where: 'category_id = ?', whereArgs: [id]);
    await db.delete('categories', where: 'id = ?', whereArgs: [id]);
  }

  // ------------------------------------------------------------------- units
  Future<List<Unit>> units() async {
    final rows = await db.query('units', orderBy: 'id');
    return rows.map(Unit.fromMap).toList();
  }

  Future<int> saveUnit(Unit u) async {
    if (u.id == null) {
      final id = await db.insert('units', u.toMap());
      await audit(db, 'unit', id, 'create');
      return id;
    }
    await db.update('units', u.toMap(), where: 'id = ?', whereArgs: [u.id]);
    return u.id!;
  }

  // ---------------------------------------------------------------- products
  static const String _productSelect = '''
    SELECT p.*, c.name AS category_name, u.name AS base_unit_name,
      (SELECT COALESCE(SUM(sb.qty_base), 0) FROM stock_balances sb WHERE sb.product_id = p.id) AS on_hand
    FROM products p
    LEFT JOIN categories c ON c.id = p.category_id
    LEFT JOIN units u ON u.id = p.base_unit_id
  ''';

  Future<List<Product>> products({
    String search = '',
    int? categoryId,
    bool activeOnly = false,
    bool lowStockOnly = false,
    int limit = 500,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (activeOnly) where.add('p.is_active = 1');
    if (categoryId != null) {
      where.add('p.category_id = ?');
      args.add(categoryId);
    }
    if (search.trim().isNotEmpty) {
      where.add('(p.name LIKE ? OR p.code LIKE ? OR COALESCE(p.barcode, \'\') LIKE ? OR p.alt_name LIKE ?)');
      final s = '%${search.trim()}%';
      args.addAll([s, s, s, s]);
    }
    final sql = '$_productSelect ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'} '
        'ORDER BY p.name LIMIT $limit';
    final rows = await db.rawQuery(sql, args);
    final list = rows.map(Product.fromMap).toList();
    if (!lowStockOnly) return list;
    return list.where((e) => e.minQty > 0 && e.onHand <= e.minQty).toList();
  }

  Future<Product?> product(int id) async {
    final rows = await db.rawQuery('$_productSelect WHERE p.id = ?', [id]);
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  Future<Product?> productByBarcode(String barcode) async {
    if (barcode.trim().isEmpty) return null;
    var rows = await db.rawQuery(
      '$_productSelect WHERE p.barcode = ? OR p.code = ? LIMIT 1',
      [barcode.trim(), barcode.trim()],
    );
    if (rows.isEmpty) {
      rows = await db.rawQuery(
        '$_productSelect WHERE p.id IN (SELECT product_id FROM product_units WHERE barcode = ?) LIMIT 1',
        [barcode.trim()],
      );
    }
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  /// Validates uniqueness of product code / barcode. Throws [DuplicateValueException].
  Future<void> _checkProductUnique(DatabaseExecutor ex, Product p) async {
    if (p.code.trim().isEmpty) {
      throw const ValidationException('كود الصنف مطلوب');
    }
    final dupCode = await ex.query(
      'products',
      where: 'code = ? AND id <> ?',
      whereArgs: [p.code.trim(), p.id ?? 0],
      limit: 1,
    );
    if (dupCode.isNotEmpty) {
      throw ValidationException('كود الصنف "${p.code}" مستخدم بالفعل');
    }
    final bc = (p.barcode ?? '').trim();
    if (bc.isNotEmpty) {
      final dupBc = await ex.query(
        'products',
        where: 'barcode = ? AND id <> ?',
        whereArgs: [bc, p.id ?? 0],
        limit: 1,
      );
      if (dupBc.isNotEmpty) {
        throw ValidationException('الباركود "$bc" مستخدم بالفعل');
      }
    }
  }

  Future<int> saveProduct(Product p) async {
    return tx((t) async {
      p.code = p.code.trim();
      p.barcode = (p.barcode ?? '').trim();
      await _checkProductUnique(t, p);
      final now = DateTime.now().toIso8601String();
      final map = {
        ...p.toMap(),
        'updated_at': now,
      };
      if (p.id == null) {
        map['created_at'] = now;
        final id = await t.insert('products', map);
        await t.insert('product_units', {
          'product_id': id,
          'unit_id': p.baseUnitId ?? 1,
          'factor_to_base': 1,
          'sale_price': p.retailPrice,
          'purchase_price': p.purchasePrice,
        });
        await audit(t, 'product', id, 'create', newValues: p.name);
        return id;
      }
      await t.update('products', map, where: 'id = ?', whereArgs: [p.id]);
      await audit(t, 'product', p.id, 'update', newValues: p.name);
      return p.id!;
    });
  }

  Future<void> setProductActive(int id, bool active) async {
    await db.update('products', {'is_active': active ? 1 : 0}, where: 'id = ?', whereArgs: [id]);
    await audit(db, 'product', id, active ? 'activate' : 'deactivate');
  }

  Future<List<ProductUnit>> productUnits(int productId) async {
    final rows = await db.rawQuery('''
      SELECT pu.*, u.name AS unit_name FROM product_units pu
      JOIN units u ON u.id = pu.unit_id
      WHERE pu.product_id = ? ORDER BY pu.factor_to_base
    ''', [productId]);
    return rows.map(ProductUnit.fromMap).toList();
  }

  Future<int> saveProductUnit(ProductUnit pu) async {
    if (pu.factorToBase <= 0) {
      throw const ValidationException('معامل التحويل يجب أن يكون أكبر من صفر');
    }
    if (pu.id == null) {
      final existing = await db.query(
        'product_units',
        where: 'product_id = ? AND unit_id = ?',
        whereArgs: [pu.productId, pu.unitId],
      );
      if (existing.isNotEmpty) {
        await db.update('product_units', pu.toMap(), where: 'id = ?', whereArgs: [existing.first['id']]);
        return existing.first['id'] as int;
      }
      return db.insert('product_units', pu.toMap());
    }
    await db.update('product_units', pu.toMap(), where: 'id = ?', whereArgs: [pu.id]);
    return pu.id!;
  }

  Future<void> deleteProductUnit(int id) async {
    await db.delete('product_units', where: 'id = ? AND factor_to_base > 1', whereArgs: [id]);
  }

  // ----------------------------------------------------------------- parties
  Future<List<Party>> parties(String type, {String search = '', bool activeOnly = false}) async {
    final where = ['p.party_type = ?'];
    final args = <Object?>[type];
    if (activeOnly) where.add('p.is_active = 1');
    if (search.trim().isNotEmpty) {
      where.add('(p.name LIKE ? OR p.code LIKE ? OR p.phone LIKE ?)');
      final s = '%${search.trim()}%';
      args.addAll([s, s, s]);
    }
    final rows = await db.rawQuery(
      'SELECT p.*, ${_partyBalanceSql(type)} AS balance FROM parties p '
      'WHERE ${where.join(' AND ')} ORDER BY p.name LIMIT 500',
      args,
    );
    return rows.map(Party.fromMap).toList();
  }

  /// Net balance for a party, in piasters. Positive means the party owes us
  /// (customer) or we owe the party (supplier).
  static String _partyBalanceSql(String type) {
    if (type == 'customer') {
      return '''(
        SELECT COALESCE(p.opening_balance,0)
        + (SELECT COALESCE(SUM(d.grand_total - d.paid_total),0) FROM documents d
             WHERE d.party_type='customer' AND d.party_id=p.id AND d.status='posted'
               AND d.doc_type='SI')
        - (SELECT COALESCE(SUM(d.grand_total - d.paid_total),0) FROM documents d
             WHERE d.party_type='customer' AND d.party_id=p.id AND d.status='posted' AND d.doc_type='SR')
        - (SELECT COALESCE(SUM(pm.amount - COALESCE((SELECT SUM(a.allocated_amount) FROM payment_allocations a WHERE a.payment_id=pm.id),0)),0)
             FROM payments pm WHERE pm.party_type='customer' AND pm.party_id=p.id AND pm.status='posted' AND pm.direction='receipt')
      )''';
    }
    return '''(
      SELECT COALESCE(p.opening_balance,0)
      + (SELECT COALESCE(SUM(d.grand_total - d.paid_total),0) FROM documents d
           WHERE d.party_type='supplier' AND d.party_id=p.id AND d.status='posted' AND d.doc_type='PI')
      - (SELECT COALESCE(SUM(d.grand_total - d.paid_total),0) FROM documents d
           WHERE d.party_type='supplier' AND d.party_id=p.id AND d.status='posted' AND d.doc_type='PR')
      - (SELECT COALESCE(SUM(pm.amount - COALESCE((SELECT SUM(a.allocated_amount) FROM payment_allocations a WHERE a.payment_id=pm.id),0)),0)
           FROM payments pm WHERE pm.party_type='supplier' AND pm.party_id=p.id AND pm.status='posted' AND pm.direction='payment')
    )''';
  }

  Future<Party?> party(int id) async {
    final rows = await db.query('parties', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final p = Party.fromMap(rows.first);
    p.balance = await partyBalance(id, p.type);
    return p;
  }

  Future<int> partyBalance(int id, String type) async {
    final rows = await db.rawQuery(
      'SELECT ${_partyBalanceSql(type)} AS balance FROM parties p WHERE p.id = ?',
      [id],
    );
    if (rows.isEmpty) return 0;
    return ((rows.first['balance'] as num?) ?? 0).round();
  }

  Future<int> saveParty(Party p) async {
    p.code = p.code.trim();
    p.name = p.name.trim();
    if (p.name.isEmpty) throw const ValidationException('اسم الطرف مطلوب');
    final dup = await db.query(
      'parties',
      where: 'code = ? AND id <> ?',
      whereArgs: [p.code, p.id ?? 0],
      limit: 1,
    );
    if (dup.isNotEmpty) throw ValidationException('الكود "${p.code}" مستخدم بالفعل');
    if (p.id == null) {
      if (p.code.isEmpty) {
        final n = await db.rawQuery('SELECT COUNT(*) AS c FROM parties WHERE party_type = ?', [p.type]);
        p.code = '${p.type == 'customer' ? 'C' : 'S'}-${((n.first['c'] as int?) ?? 0) + 1}';
      }
      final id = await db.insert('parties', {
        ...p.toMap(),
        'created_at': DateTime.now().toIso8601String(),
      });
      await audit(db, 'party', id, 'create', newValues: p.name);
      return id;
    }
    await db.update('parties', p.toMap(), where: 'id = ?', whereArgs: [p.id]);
    await audit(db, 'party', p.id, 'update', newValues: p.name);
    return p.id!;
  }

  Future<void> setPartyActive(int id, bool active) async {
    await db.update('parties', {'is_active': active ? 1 : 0}, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<AuditEntry>> auditLog({int limit = 100}) async {
    final rows = await db.query('audit_log', orderBy: 'id DESC', limit: limit);
    return rows
        .map((r) => AuditEntry(
              (r['id'] as int?) ?? 0,
              DateTime.tryParse((r['action_date'] as String?) ?? '') ?? DateTime.now(),
              (r['entity_type'] as String?) ?? '',
              (r['action'] as String?) ?? '',
              (r['reason'] as String?) ?? '',
            ))
        .toList();
  }
}

class ValidationException implements Exception {
  final String message;
  const ValidationException(this.message);
  @override
  String toString() => message;
}

class DuplicateValueException extends ValidationException {
  const DuplicateValueException(super.message);
}
