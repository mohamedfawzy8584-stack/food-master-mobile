import 'format.dart';
import 'models.dart';
import 'repo.dart';
import 'repo_stock.dart';

/// Dashboard aggregates and report builders.
extension RepoReports on Repo {
  Future<DashboardData> dashboard() async {
    final today = DateTime.now();
    final t = fmtDbDate(startOfDay(today));
    final monthStart = fmtDbDate(startOfMonth(today));
    final d = DashboardData();

    final sales = await raw('''
      SELECT COALESCE(SUM(grand_total),0) AS total, COUNT(*) AS cnt FROM documents
      WHERE doc_type='SI' AND status='posted' AND doc_date = ?''', [t]);
    d.todaySales = ((sales.first['total'] as num?) ?? 0).round();
    d.todayInvoices = (sales.first['cnt'] as int?) ?? 0;

    final purch = await raw('''
      SELECT COALESCE(SUM(grand_total),0) AS total FROM documents
      WHERE doc_type='PI' AND status='posted' AND doc_date = ?''', [t]);
    d.todayPurchases = ((purch.first['total'] as num?) ?? 0).round();

    final month = await raw('''
      SELECT COALESCE(SUM(grand_total),0) AS total FROM documents
      WHERE doc_type='SI' AND status='posted' AND doc_date >= ?''', [monthStart]);
    d.monthSales = ((month.first['total'] as num?) ?? 0).round();

    final stock = await raw('''
      SELECT COALESCE(SUM(sb.qty_base * p.avg_cost),0) AS v
      FROM stock_balances sb JOIN products p ON p.id = sb.product_id''');
    d.stockValue = ((stock.first['v'] as num?) ?? 0).round();

    final recv = await raw('''
      SELECT COALESCE(SUM(grand_total - paid_total),0) AS v FROM documents
      WHERE doc_type='SI' AND status='posted' ''');
    final recvReturns = await raw('''
      SELECT COALESCE(SUM(grand_total - paid_total),0) AS v FROM documents
      WHERE doc_type='SR' AND status='posted' ''');
    final advances = await raw('''
      SELECT COALESCE(SUM(pm.amount - COALESCE((SELECT SUM(a.allocated_amount) FROM payment_allocations a WHERE a.payment_id = pm.id),0)),0) AS v
      FROM payments pm WHERE pm.status='posted' AND pm.direction='receipt' ''');
    d.receivables = ((recv.first['v'] as num?) ?? 0).round() -
        ((recvReturns.first['v'] as num?) ?? 0).round() -
        ((advances.first['v'] as num?) ?? 0).round();

    final pay = await raw('''
      SELECT COALESCE(SUM(grand_total - paid_total),0) AS v FROM documents
      WHERE doc_type='PI' AND status='posted' ''');
    final payReturns = await raw('''
      SELECT COALESCE(SUM(grand_total - paid_total),0) AS v FROM documents
      WHERE doc_type='PR' AND status='posted' ''');
    d.payables = ((pay.first['v'] as num?) ?? 0).round() - ((payReturns.first['v'] as num?) ?? 0).round();

    final cashRows = await raw('''
      SELECT COALESCE(SUM(opening_balance),0) +
        COALESCE((SELECT SUM(amount) FROM payments WHERE status='posted' AND direction='receipt'),0) -
        COALESCE((SELECT SUM(amount) FROM payments WHERE status='posted' AND direction='payment'),0) -
        COALESCE((SELECT SUM(amount) FROM expenses WHERE status='posted'),0) AS v
      FROM cash_accounts''');
    d.cashBalance = ((cashRows.first['v'] as num?) ?? 0).round();

    // Last 7 days sales
    final days = <DayPoint>[];
    for (var i = 6; i >= 0; i--) {
      final day = startOfDay(today).subtract(Duration(days: i));
      final rows = await raw('''
        SELECT COALESCE(SUM(grand_total),0) AS total FROM documents
        WHERE doc_type='SI' AND status='posted' AND doc_date = ?''', [fmtDbDate(day)]);
      days.add(DayPoint(day, ((rows.first['total'] as num?) ?? 0).round()));
    }
    d.last7Days = days;

    final top = await raw('''
      SELECT p.name AS name, SUM(di.qty_base) AS qty, SUM(di.line_total) AS total
      FROM document_items di
      JOIN documents d ON d.id = di.document_id
      JOIN products p ON p.id = di.product_id
      WHERE d.doc_type='SI' AND d.status='posted' AND d.doc_date >= ?
      GROUP BY di.product_id ORDER BY total DESC LIMIT 5
    ''', [monthStart]);
    d.topProducts = top
        .map((m) => TopProduct(
              (m['name'] as String?) ?? '',
              ((m['qty'] as num?) ?? 0).toDouble(),
              ((m['total'] as num?) ?? 0).round(),
            ))
        .toList();

    final recent = await raw('''
      SELECT d.*, COALESCE(p.name,'') AS party_name, COALESCE(w.name,'') AS warehouse_name
      FROM documents d
      LEFT JOIN parties p ON p.id = d.party_id
      LEFT JOIN warehouses w ON w.id = d.warehouse_id
      ORDER BY d.id DESC LIMIT 6
    ''');
    d.recentDocs = recent.map(DocumentHeader.fromMap).toList();

    final low = await productTotals(lowOnly: true);
    d.lowStock = low.take(20).toList();
    d.lowStockCount = low.length;

    final st = await settings();
    final expiring = await expiringLots(days: st.expiryAlertDays);
    d.expiring = expiring.take(20).toList();
    d.expiringCount = expiring.length;
    return d;
  }

  ReportTable _table({
    required String title,
    String subtitle = '',
    required List<String> headers,
    required List<List<String>> rows,
    List<String>? totals,
    Set<int> numeric = const {},
    Map<String, String> filters = const {},
  }) => ReportTable(
    title: title,
    subtitle: subtitle,
    headers: headers,
    rows: rows,
    totals: totals,
    numericColumns: numeric,
    filterLines: filters,
  );

  String _money(int v) => (v / 100).toStringAsFixed(2);

  Future<ReportTable> salesDetail({
    required DateTime from,
    required DateTime to,
    int? warehouseId,
    int? partyId,
  }) async {
    final where = ["d.doc_type='SI'", "d.status='posted'", 'd.doc_date BETWEEN ? AND ?'];
    final args = <Object?>[fmtDbDate(from), fmtDbDate(to)];
    if (warehouseId != null) {
      where.add('d.warehouse_id = ?');
      args.add(warehouseId);
    }
    if (partyId != null) {
      where.add('d.party_id = ?');
      args.add(partyId);
    }
    final rows = await raw('''
      SELECT d.doc_no, d.doc_date, COALESCE(p.name,'') AS party, COALESCE(w.name,'') AS wh,
             d.subtotal, d.discount_total, d.tax_total, d.grand_total, d.paid_total
      FROM documents d
      LEFT JOIN parties p ON p.id = d.party_id
      LEFT JOIN warehouses w ON w.id = d.warehouse_id
      WHERE ${where.join(' AND ')} ORDER BY d.doc_date, d.id
    ''', args);
    var tGrand = 0, tPaid = 0, tDisc = 0, tTax = 0;
    final out = <List<String>>[];
    for (final r in rows) {
      final grand = ((r['grand_total'] as num?) ?? 0).round();
      final paid = ((r['paid_total'] as num?) ?? 0).round();
      final disc = ((r['discount_total'] as num?) ?? 0).round();
      final tax = ((r['tax_total'] as num?) ?? 0).round();
      tGrand += grand;
      tPaid += paid;
      tDisc += disc;
      tTax += tax;
      out.add([
        (r['doc_no'] as String?) ?? '',
        fmtDate(parseDbDate(r['doc_date'] as String?)),
        (r['party'] as String?) ?? '',
        (r['wh'] as String?) ?? '',
        _money(disc),
        _money(tax),
        _money(grand),
        _money(grand - paid),
      ]);
    }
    return _table(
      title: 'تفاصيل فواتير البيع',
      subtitle: '${fmtDate(from)} إلى ${fmtDate(to)}',
      headers: const ['رقم الفاتورة', 'التاريخ', 'العميل', 'المخزن', 'الخصم', 'الضريبة', 'الإجمالي', 'المتبقي'],
      rows: out,
      totals: ['', '', '', 'الإجمالي', _money(tDisc), _money(tTax), _money(tGrand), _money(tGrand - tPaid)],
      numeric: {4, 5, 6, 7},
      filters: {'الفترة': '${fmtDate(from)} - ${fmtDate(to)}'},
    );
  }

  Future<ReportTable> purchasesDetail({
    required DateTime from,
    required DateTime to,
    int? warehouseId,
    int? partyId,
  }) async {
    final where = ["d.doc_type='PI'", "d.status='posted'", 'd.doc_date BETWEEN ? AND ?'];
    final args = <Object?>[fmtDbDate(from), fmtDbDate(to)];
    if (warehouseId != null) {
      where.add('d.warehouse_id = ?');
      args.add(warehouseId);
    }
    if (partyId != null) {
      where.add('d.party_id = ?');
      args.add(partyId);
    }
    final rows = await raw('''
      SELECT d.doc_no, d.doc_date, COALESCE(p.name,'') AS party, COALESCE(w.name,'') AS wh,
             d.discount_total, d.tax_total, d.grand_total, d.paid_total
      FROM documents d
      LEFT JOIN parties p ON p.id = d.party_id
      LEFT JOIN warehouses w ON w.id = d.warehouse_id
      WHERE ${where.join(' AND ')} ORDER BY d.doc_date, d.id
    ''', args);
    var tGrand = 0, tPaid = 0;
    final out = <List<String>>[];
    for (final r in rows) {
      final grand = ((r['grand_total'] as num?) ?? 0).round();
      final paid = ((r['paid_total'] as num?) ?? 0).round();
      tGrand += grand;
      tPaid += paid;
      out.add([
        (r['doc_no'] as String?) ?? '',
        fmtDate(parseDbDate(r['doc_date'] as String?)),
        (r['party'] as String?) ?? '',
        (r['wh'] as String?) ?? '',
        _money(((r['discount_total'] as num?) ?? 0).round()),
        _money(grand),
        _money(grand - paid),
      ]);
    }
    return _table(
      title: 'تفاصيل فواتير الشراء',
      subtitle: '${fmtDate(from)} إلى ${fmtDate(to)}',
      headers: const ['رقم الفاتورة', 'التاريخ', 'المورد', 'المخزن', 'الخصم', 'الإجمالي', 'المتبقي'],
      rows: out,
      totals: ['', '', '', 'الإجمالي', '', _money(tGrand), _money(tGrand - tPaid)],
      numeric: {4, 5, 6},
    );
  }

  Future<ReportTable> salesSummary({
    required DateTime from,
    required DateTime to,
    int? warehouseId,
  }) async {
    final rows = await raw('''
      SELECT d.doc_date AS day,
             COALESCE(SUM(d.grand_total),0) AS total,
             COALESCE(SUM(d.discount_total),0) AS disc,
             COUNT(*) AS cnt
      FROM documents d
      WHERE d.doc_type='SI' AND d.status='posted' AND d.doc_date BETWEEN ? AND ?
        ${warehouseId != null ? 'AND d.warehouse_id = ?' : ''}
      GROUP BY d.doc_date ORDER BY d.doc_date
    ''', [fmtDbDate(from), fmtDbDate(to), if (warehouseId != null) warehouseId]);
    var total = 0, disc = 0, cnt = 0;
    final out = <List<String>>[];
    for (final r in rows) {
      final v = ((r['total'] as num?) ?? 0).round();
      total += v;
      disc += ((r['disc'] as num?) ?? 0).round();
      cnt += (r['cnt'] as int?) ?? 0;
      out.add([
        fmtDate(parseDbDate(r['day'] as String?)),
        '${r['cnt']}',
        _money(((r['disc'] as num?) ?? 0).round()),
        _money(v),
      ]);
    }
    return _table(
      title: 'ملخص المبيعات',
      subtitle: '${fmtDate(from)} إلى ${fmtDate(to)}',
      headers: const ['التاريخ', 'عدد الفواتير', 'الخصم', 'المبيعات'],
      rows: out,
      totals: ['الإجمالي', '$cnt', _money(disc), _money(total)],
      numeric: {1, 2, 3},
    );
  }

  Future<ReportTable> salesByProduct({
    required DateTime from,
    required DateTime to,
    int? warehouseId,
  }) async {
    final rows = await raw('''
      SELECT p.code, p.name, u.name AS unit,
             SUM(di.qty_base) AS qty,
             SUM(di.line_total) AS total,
             SUM(di.qty_base * di.unit_cost_at_posting) AS cost
      FROM document_items di
      JOIN documents d ON d.id = di.document_id
      JOIN products p ON p.id = di.product_id
      LEFT JOIN units u ON u.id = p.base_unit_id
      WHERE d.doc_type='SI' AND d.status='posted' AND d.doc_date BETWEEN ? AND ?
        ${warehouseId != null ? 'AND d.warehouse_id = ?' : ''}
      GROUP BY di.product_id ORDER BY total DESC
    ''', [fmtDbDate(from), fmtDbDate(to), if (warehouseId != null) warehouseId]);
    var tQty = 0.0, tTotal = 0, tCost = 0;
    final out = <List<String>>[];
    for (final r in rows) {
      final qty = ((r['qty'] as num?) ?? 0).toDouble();
      final total = ((r['total'] as num?) ?? 0).round();
      final cost = ((r['cost'] as num?) ?? 0).round();
      tQty += qty;
      tTotal += total;
      tCost += cost;
      out.add([
        (r['code'] as String?) ?? '',
        (r['name'] as String?) ?? '',
        fmtQty(qty),
        _money(total),
        _money(total - cost),
      ]);
    }
    return _table(
      title: 'المبيعات حسب الصنف',
      subtitle: '${fmtDate(from)} إلى ${fmtDate(to)}',
      headers: const ['الكود', 'الصنف', 'الكمية', 'المبيعات', 'هامش الربح'],
      rows: out,
      totals: ['', 'الإجمالي', fmtQty(tQty), _money(tTotal), _money(tTotal - tCost)],
      numeric: {2, 3, 4},
    );
  }

  Future<ReportTable> salesByCustomer({
    required DateTime from,
    required DateTime to,
  }) async {
    final rows = await raw('''
      SELECT COALESCE(p.name,'بدون عميل') AS name, COUNT(*) AS cnt,
             COALESCE(SUM(d.grand_total),0) AS total
      FROM documents d LEFT JOIN parties p ON p.id = d.party_id
      WHERE d.doc_type='SI' AND d.status='posted' AND d.doc_date BETWEEN ? AND ?
      GROUP BY d.party_id ORDER BY total DESC
    ''', [fmtDbDate(from), fmtDbDate(to)]);
    var total = 0, cnt = 0;
    final out = <List<String>>[];
    for (final r in rows) {
      final v = ((r['total'] as num?) ?? 0).round();
      total += v;
      cnt += (r['cnt'] as int?) ?? 0;
      out.add([(r['name'] as String?) ?? '', '${r['cnt']}', _money(v)]);
    }
    return _table(
      title: 'المبيعات حسب العميل',
      subtitle: '${fmtDate(from)} إلى ${fmtDate(to)}',
      headers: const ['العميل', 'عدد الفواتير', 'الإجمالي'],
      rows: out,
      totals: ['الإجمالي', '$cnt', _money(total)],
      numeric: {1, 2},
    );
  }

  Future<ReportTable> stockReport({int? warehouseId, String search = ''}) async {
    final rows = await balances(warehouseId: warehouseId, search: search, limit: 2000);
    var totalValue = 0;
    final out = <List<String>>[];
    for (final r in rows) {
      totalValue += r.value;
      out.add([
        r.productCode,
        r.productName,
        r.warehouseName,
        r.lotNumber,
        fmtQty(r.qtyBase),
        _money(r.avgCost),
        _money(r.value),
      ]);
    }
    return _table(
      title: 'أرصدة المخزون',
      subtitle: warehouseId == null ? 'كل المخازن' : '',
      headers: const ['الكود', 'الصنف', 'المخزن', 'التشغيلة', 'الكمية', 'متوسط التكلفة', 'القيمة'],
      rows: out,
      totals: ['', 'الإجمالي', '', '', '', '', _money(totalValue)],
      numeric: {4, 5, 6},
    );
  }

  Future<ReportTable> lowStockReport() async {
    final rows = await productTotals(lowOnly: true);
    final out = rows
        .map((r) => [r.productCode, r.productName, fmtQty(r.qtyBase), fmtQty(r.minQty)])
        .toList();
    return _table(
      title: 'أصناف تحت حد الطلب',
      headers: const ['الكود', 'الصنف', 'المتاح', 'حد الطلب'],
      rows: out,
      numeric: {2, 3},
    );
  }

  Future<ReportTable> expiryReport({int days = 30}) async {
    final rows = await expiringLots(days: days);
    final out = rows
        .map((r) => [
              r.productName,
              r.lotNumber,
              r.expiryDate == null ? '' : fmtDate(r.expiryDate!),
              r.warehouseName,
              fmtQty(r.qtyBase),
            ])
        .toList();
    return _table(
      title: 'تشغيلات قريبة الانتهاء',
      subtitle: 'خلال $days يوماً',
      headers: const ['الصنف', 'التشغيلة', 'تاريخ الانتهاء', 'المخزن', 'الكمية'],
      rows: out,
      numeric: {4},
    );
  }

  Future<ReportTable> productCardReport(
    int productId, {
    DateTime? from,
    DateTime? to,
  }) async {
    final product = await this.product(productId);
    final rows = await productCard(productId, from: from, to: to, limit: 1000);
    final out = rows
        .map((m) => [
              fmtDate(m.date),
              m.typeLabel,
              m.docNo,
              m.lotNumber,
              m.qtyIn > 0 ? fmtQty(m.qtyIn) : '',
              m.qtyOut > 0 ? fmtQty(m.qtyOut) : '',
              fmtQty(m.balanceAfter),
            ])
        .toList();
    return _table(
      title: 'كارت صنف: ${product?.name ?? ''}',
      subtitle: product == null ? '' : 'الكود ${product.code}',
      headers: const ['التاريخ', 'الحركة', 'المستند', 'التشغيلة', 'وارد', 'صادر', 'الرصيد'],
      rows: out,
      numeric: {4, 5, 6},
    );
  }

  Future<ReportTable> partyStatement(
    String partyType,
    int partyId, {
    DateTime? from,
    DateTime? to,
  }) async {
    final party = await this.party(partyId);
    final where = ["d.party_type = ?", "d.party_id = ?", "d.status = 'posted'"];
    final args = <Object?>[partyType, partyId];
    if (from != null) {
      where.add('d.doc_date >= ?');
      args.add(fmtDbDate(from));
    }
    if (to != null) {
      where.add('d.doc_date <= ?');
      args.add(fmtDbDate(to));
    }
    final docs = await raw('''
      SELECT d.doc_no, d.doc_date, d.doc_type, d.grand_total, d.paid_total
      FROM documents d WHERE ${where.join(' AND ')} ORDER BY d.doc_date, d.id
    ''', args);
    final pays = await raw('''
      SELECT payment_no, payment_date, direction, amount FROM payments
      WHERE party_type = ? AND party_id = ? AND status='posted'
      ${from != null ? 'AND payment_date >= ?' : ''} ${to != null ? 'AND payment_date <= ?' : ''}
      ORDER BY payment_date, id
    ''', [
      partyType,
      partyId,
      if (from != null) fmtDbDate(from),
      if (to != null) fmtDbDate(to),
    ]);
    final entries = <MapEntry<DateTime, List<String>>>[];
    for (final d in docs) {
      final type = DocTypeX.fromCode((d['doc_type'] as String?) ?? 'SI');
      final grand = ((d['grand_total'] as num?) ?? 0).round();
      final isDebit = type == DocType.salesInvoice || type == DocType.purchaseInvoice;
      entries.add(MapEntry(
        parseDbDate(d['doc_date'] as String?),
        [
          fmtDate(parseDbDate(d['doc_date'] as String?)),
          '${type.label} ${d['doc_no']}',
          isDebit ? _money(grand) : '',
          isDebit ? '' : _money(grand),
        ],
      ));
    }
    for (final p in pays) {
      final amount = ((p['amount'] as num?) ?? 0).round();
      final isReceipt = p['direction'] == 'receipt';
      entries.add(MapEntry(
        parseDbDate(p['payment_date'] as String?),
        [
          fmtDate(parseDbDate(p['payment_date'] as String?)),
          '${isReceipt ? 'سند قبض' : 'سند صرف'} ${p['payment_no']}',
          isReceipt ? '' : _money(amount),
          isReceipt ? _money(amount) : '',
        ],
      ));
    }
    entries.sort((a, b) => a.key.compareTo(b.key));
    final opening = (party?.openingBalance ?? 0) - _sumOpen(party, partyType);
    var balance = opening;
    final out = <List<String>>[];
    if (opening != 0) {
      out.add(['', 'رصيد افتتاحي', opening > 0 ? _money(opening) : '', opening > 0 ? '' : _money(-opening)]);
    }
    for (final e in entries) {
      final debit = e.value[2].isEmpty ? 0 : (double.parse(e.value[2]) * 100).round();
      final credit = e.value[3].isEmpty ? 0 : (double.parse(e.value[3]) * 100).round();
      balance += debit - credit;
      out.add([e.value[0], e.value[1], e.value[2], e.value[3], _money(balance.abs())]);
    }
    return _table(
      title: 'كشف حساب: ${party?.name ?? ''}',
      subtitle: partyType == 'customer' ? 'عميل' : 'مورد',
      headers: const ['التاريخ', 'البيان', 'مدين', 'دائن', 'الرصيد'],
      rows: out,
      totals: ['', 'الرصيد الحالي', '', '', _money(balance.abs())],
      numeric: {2, 3, 4},
    );
  }

  /// Opening balance already reflects documents through the party balance
  /// formula, so the statement opening is the raw opening balance.
  int _sumOpen(Party? party, String type) => 0;

  Future<ReportTable> receivablesAging() async {
    final today = DateTime.now();
    final rows = await raw('''
      SELECT d.doc_no, d.doc_date, COALESCE(p.name,'') AS party,
             d.grand_total - d.paid_total AS remaining
      FROM documents d LEFT JOIN parties p ON p.id = d.party_id
      WHERE d.doc_type='SI' AND d.status='posted' AND d.grand_total > d.paid_total
      ORDER BY d.doc_date
    ''');
    final buckets = <String, int>{'0-30': 0, '31-60': 0, '61-90': 0, 'أكثر من 90': 0};
    final out = <List<String>>[];
    for (final r in rows) {
      final date = parseDbDate(r['doc_date'] as String?);
      final days = today.difference(date).inDays;
      final key = days <= 30
          ? '0-30'
          : days <= 60
              ? '31-60'
              : days <= 90
                  ? '61-90'
                  : 'أكثر من 90';
      final remaining = ((r['remaining'] as num?) ?? 0).round();
      buckets[key] = (buckets[key] ?? 0) + remaining;
      out.add([
        (r['doc_no'] as String?) ?? '',
        fmtDate(date),
        (r['party'] as String?) ?? '',
        '$days',
        _money(remaining),
      ]);
    }
    final total = buckets.values.fold<int>(0, (s, v) => s + v);
    return _table(
      title: 'أعمار الديون - مستحقات العملاء',
      subtitle: '0-30: ${_money(buckets['0-30']!)} | 31-60: ${_money(buckets['31-60']!)} | '
          '61-90: ${_money(buckets['61-90']!)} | +90: ${_money(buckets['أكثر من 90']!)}',
      headers: const ['الفاتورة', 'التاريخ', 'العميل', 'العمر (يوم)', 'المتبقي'],
      rows: out,
      totals: ['', '', '', 'الإجمالي', _money(total)],
      numeric: {3, 4},
    );
  }

  Future<ReportTable> expensesReport({DateTime? from, DateTime? to}) async {
    final where = ["status='posted'"];
    final args = <Object?>[];
    if (from != null) {
      where.add('expense_date >= ?');
      args.add(fmtDbDate(from));
    }
    if (to != null) {
      where.add('expense_date <= ?');
      args.add(fmtDbDate(to));
    }
    final rows = await raw('''
      SELECT e.expense_no, e.expense_date, e.description, e.amount,
             COALESCE(c.name,'') AS category
      FROM expenses e LEFT JOIN expense_categories c ON c.id = e.category_id
      WHERE ${where.join(' AND ')} ORDER BY e.expense_date
    ''', args);
    var total = 0;
    final out = <List<String>>[];
    for (final r in rows) {
      final amount = ((r['amount'] as num?) ?? 0).round();
      total += amount;
      out.add([
        (r['expense_no'] as String?) ?? '',
        fmtDate(parseDbDate(r['expense_date'] as String?)),
        (r['category'] as String?) ?? '',
        (r['description'] as String?) ?? '',
        _money(amount),
      ]);
    }
    return _table(
      title: 'المصروفات',
      headers: const ['رقم السند', 'التاريخ', 'التصنيف', 'البيان', 'المبلغ'],
      rows: out,
      totals: ['', '', '', 'الإجمالي', _money(total)],
      numeric: {4},
    );
  }

  Future<ReportTable> profitReport({required DateTime from, required DateTime to}) async {
    final sales = await raw('''
      SELECT COALESCE(SUM(di.line_total),0) AS total,
             COALESCE(SUM(di.qty_base * di.unit_cost_at_posting),0) AS cost
      FROM document_items di JOIN documents d ON d.id = di.document_id
      WHERE d.doc_type='SI' AND d.status='posted' AND d.doc_date BETWEEN ? AND ?
    ''', [fmtDbDate(from), fmtDbDate(to)]);
    final returns = await raw('''
      SELECT COALESCE(SUM(grand_total),0) AS total FROM documents
      WHERE doc_type='SR' AND status='posted' AND doc_date BETWEEN ? AND ?
    ''', [fmtDbDate(from), fmtDbDate(to)]);
    final expensesRows = await raw('''
      SELECT COALESCE(SUM(amount),0) AS total FROM expenses
      WHERE status='posted' AND expense_date BETWEEN ? AND ?
    ''', [fmtDbDate(from), fmtDbDate(to)]);

    final salesTotal = ((sales.first['total'] as num?) ?? 0).round();
    final cogs = ((sales.first['cost'] as num?) ?? 0).round();
    final returnsTotal = ((returns.first['total'] as num?) ?? 0).round();
    final expensesTotal = ((expensesRows.first['total'] as num?) ?? 0).round();
    final netSales = salesTotal - returnsTotal;
    final gross = netSales - cogs;
    final net = gross - expensesTotal;
    return _table(
      title: 'ملخص الأرباح والخسائر التقديري',
      subtitle: '${fmtDate(from)} إلى ${fmtDate(to)} - تقديري وليس محاسبة مزدوجة',
      headers: const ['البند', 'القيمة'],
      rows: [
        ['إجمالي المبيعات', _money(salesTotal)],
        ['مرتجع المبيعات', '- ${_money(returnsTotal)}'],
        ['صافي المبيعات', _money(netSales)],
        ['تكلفة البضاعة المباعة', '- ${_money(cogs)}'],
        ['مجمل الربح', _money(gross)],
        ['المصروفات التشغيلية', '- ${_money(expensesTotal)}'],
        ['صافي الربح التقديري', _money(net)],
      ],
      numeric: {1},
    );
  }

  Future<ReportTable> auditReport({int limit = 200}) async {
    final entries = await auditLog(limit: limit);
    return _table(
      title: 'سجل التدقيق',
      headers: const ['التاريخ', 'النوع', 'الإجراء', 'ملاحظات'],
      rows: entries
          .map((e) => [fmtDateTimeAr(e.date), e.entityType, e.action, e.reason])
          .toList(),
    );
  }
}
