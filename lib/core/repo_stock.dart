import 'format.dart';
import 'models.dart';
import 'repo.dart';

/// Stock views: balances, product card, lots and valuation.
extension RepoStock on Repo {
  Future<List<BalanceRow>> balances({
    int? warehouseId,
    String search = '',
    bool lowOnly = false,
    bool positiveOnly = true,
    int limit = 500,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (warehouseId != null) {
      where.add('sb.warehouse_id = ?');
      args.add(warehouseId);
    }
    if (positiveOnly) where.add('sb.qty_base > 0.0001');
    if (search.trim().isNotEmpty) {
      where.add('(p.name LIKE ? OR p.code LIKE ?)');
      final s = '%${search.trim()}%';
      args.addAll([s, s]);
    }
    final rows = await db.rawQuery('''
      SELECT p.id AS product_id, p.code AS product_code, p.name AS product_name,
             p.min_qty, p.track_expiry, p.avg_cost,
             u.name AS unit_name, sb.warehouse_id, w.name AS warehouse_name,
             sb.qty_base, sb.lot_id, COALESCE(l.lot_number,'') AS lot_number, l.expiry_date
      FROM stock_balances sb
      JOIN products p ON p.id = sb.product_id
      JOIN warehouses w ON w.id = sb.warehouse_id
      LEFT JOIN units u ON u.id = p.base_unit_id
      LEFT JOIN lots l ON l.id = sb.lot_id
      ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'}
      ORDER BY p.name, w.name LIMIT $limit
    ''', args);
    var list = rows
        .map((m) => BalanceRow(
              productId: (m['product_id'] as int?) ?? 0,
              productCode: (m['product_code'] as String?) ?? '',
              productName: (m['product_name'] as String?) ?? '',
              unitName: (m['unit_name'] as String?) ?? '',
              warehouseId: m['warehouse_id'] as int?,
              warehouseName: (m['warehouse_name'] as String?) ?? '',
              qtyBase: ((m['qty_base'] as num?) ?? 0).toDouble(),
              avgCost: ((m['avg_cost'] as num?) ?? 0).round(),
              minQty: ((m['min_qty'] as num?) ?? 0).toDouble(),
              trackExpiry: ((m['track_expiry'] as int?) ?? 0) == 1,
              lotId: m['lot_id'] as int?,
              lotNumber: (m['lot_number'] as String?) ?? '',
              expiryDate: m['expiry_date'] == null ? null : DateTime.tryParse(m['expiry_date'] as String),
            ))
        .toList();
    if (lowOnly) {
      final totals = <int, double>{};
      for (final r in list) {
        totals[r.productId] = (totals[r.productId] ?? 0) + r.qtyBase;
      }
      list = list.where((r) => r.minQty > 0 && (totals[r.productId] ?? 0) <= r.minQty).toList();
    }
    return list;
  }

  /// One line per product, summed across warehouses.
  Future<List<BalanceRow>> productTotals({String search = '', bool lowOnly = false}) async {
    final rows = await balances(search: search, limit: 2000);
    final map = <int, BalanceRow>{};
    for (final r in rows) {
      final existing = map[r.productId];
      if (existing == null) {
        map[r.productId] = BalanceRow(
          productId: r.productId,
          productCode: r.productCode,
          productName: r.productName,
          unitName: r.unitName,
          qtyBase: r.qtyBase,
          avgCost: r.avgCost,
          minQty: r.minQty,
          trackExpiry: r.trackExpiry,
        );
      } else {
        existing.qtyBase += r.qtyBase;
      }
    }
    var list = map.values.toList()..sort((a, b) => a.productName.compareTo(b.productName));
    if (lowOnly) list = list.where((e) => e.minQty > 0 && e.qtyBase <= e.minQty).toList();
    return list;
  }

  Future<int> stockValue({int? warehouseId}) async {
    final rows = await db.rawQuery('''
      SELECT COALESCE(SUM(sb.qty_base * p.avg_cost), 0) AS v
      FROM stock_balances sb JOIN products p ON p.id = sb.product_id
      ${warehouseId != null ? 'WHERE sb.warehouse_id = ?' : ''}
    ''', [if (warehouseId != null) warehouseId]);
    return ((rows.first['v'] as num?) ?? 0).round();
  }

  Future<List<MovementRow>> productCard(
    int productId, {
    int? warehouseId,
    DateTime? from,
    DateTime? to,
    int limit = 300,
  }) async {
    final where = ['sm.product_id = ?'];
    final args = <Object?>[productId];
    if (warehouseId != null) {
      where.add('sm.warehouse_id = ?');
      args.add(warehouseId);
    }
    if (from != null) {
      where.add('sm.movement_date >= ?');
      args.add(fmtDbDate(from));
    }
    if (to != null) {
      where.add('sm.movement_date <= ?');
      args.add(fmtDbDate(to));
    }
    final rows = await db.rawQuery('''
      SELECT sm.*, p.name AS product_name, w.name AS warehouse_name,
             COALESCE(l.lot_number,'') AS lot_number, COALESCE(d.doc_no,'') AS doc_no
      FROM stock_movements sm
      JOIN products p ON p.id = sm.product_id
      JOIN warehouses w ON w.id = sm.warehouse_id
      LEFT JOIN lots l ON l.id = sm.lot_id
      LEFT JOIN documents d ON d.id = sm.document_id
      WHERE ${where.join(' AND ')}
      ORDER BY sm.movement_date ASC, sm.id ASC LIMIT $limit
    ''', args);
    return rows
        .map((m) => MovementRow(
              id: (m['id'] as int?) ?? 0,
              date: parseDbDate(m['movement_date'] as String?),
              movementType: (m['movement_type'] as String?) ?? '',
              productName: (m['product_name'] as String?) ?? '',
              warehouseName: (m['warehouse_name'] as String?) ?? '',
              lotNumber: (m['lot_number'] as String?) ?? '',
              qtyIn: ((m['qty_in'] as num?) ?? 0).toDouble(),
              qtyOut: ((m['qty_out'] as num?) ?? 0).toDouble(),
              balanceAfter: ((m['balance_after'] as num?) ?? 0).toDouble(),
              unitCost: ((m['unit_cost'] as num?) ?? 0).round(),
              docNo: (m['doc_no'] as String?) ?? '',
              notes: (m['notes'] as String?) ?? '',
            ))
        .toList();
  }

  Future<List<Lot>> lots({int? productId, bool withStock = true}) async {
    final rows = await db.rawQuery('''
      SELECT l.*, COALESCE((SELECT SUM(sb.qty_base) FROM stock_balances sb WHERE sb.lot_id = l.id), 0) AS qty
      FROM lots l
      ${productId != null ? 'WHERE l.product_id = ?' : ''}
      ORDER BY CASE WHEN l.expiry_date IS NULL THEN 1 ELSE 0 END, l.expiry_date
    ''', [if (productId != null) productId]);
    final list = rows.map(Lot.fromMap).toList();
    if (withStock) return list;
    return list;
  }

  Future<List<BalanceRow>> expiringLots({int days = 30}) async {
    final limitDate = fmtDbDate(DateTime.now().add(Duration(days: days)));
    final rows = await db.rawQuery('''
      SELECT p.id AS product_id, p.code AS product_code, p.name AS product_name,
             p.min_qty, p.track_expiry, p.avg_cost, u.name AS unit_name,
             sb.warehouse_id, w.name AS warehouse_name, sb.qty_base,
             sb.lot_id, l.lot_number, l.expiry_date
      FROM stock_balances sb
      JOIN products p ON p.id = sb.product_id
      JOIN warehouses w ON w.id = sb.warehouse_id
      LEFT JOIN units u ON u.id = p.base_unit_id
      JOIN lots l ON l.id = sb.lot_id
      WHERE sb.qty_base > 0.0001 AND l.expiry_date IS NOT NULL AND l.expiry_date <= ?
      ORDER BY l.expiry_date
    ''', [limitDate]);
    return rows
        .map((m) => BalanceRow(
              productId: (m['product_id'] as int?) ?? 0,
              productCode: (m['product_code'] as String?) ?? '',
              productName: (m['product_name'] as String?) ?? '',
              unitName: (m['unit_name'] as String?) ?? '',
              warehouseId: m['warehouse_id'] as int?,
              warehouseName: (m['warehouse_name'] as String?) ?? '',
              qtyBase: ((m['qty_base'] as num?) ?? 0).toDouble(),
              avgCost: ((m['avg_cost'] as num?) ?? 0).round(),
              minQty: ((m['min_qty'] as num?) ?? 0).toDouble(),
              trackExpiry: true,
              lotId: m['lot_id'] as int?,
              lotNumber: (m['lot_number'] as String?) ?? '',
              expiryDate: m['expiry_date'] == null ? null : DateTime.tryParse(m['expiry_date'] as String),
            ))
        .toList();
  }

  Future<int> createLot(Lot lot) async {
    final existing = await db.query(
      'lots',
      where: 'product_id = ? AND lot_number = ?',
      whereArgs: [lot.productId, lot.lotNumber],
    );
    if (existing.isNotEmpty) return existing.first['id'] as int;
    return db.insert('lots', {
      ...lot.toMap(),
      'created_at': DateTime.now().toIso8601String(),
    });
  }
}
