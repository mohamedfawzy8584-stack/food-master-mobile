import 'package:flutter/material.dart';

import '../core/export.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/repo_reports.dart';
import '../main.dart';
import 'theme.dart';
import 'widgets.dart';

class ReportsPage extends StatelessWidget {
  const ReportsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.repoOf(context);
    final items = <_ReportItem>[
      _ReportItem('ملخص المبيعات', 'مبيعات يومية بإجمالي الفترة', Icons.show_chart_rounded, () async {
        final now = DateTime.now();
        return repo.salesSummary(from: startOfMonth(now), to: now);
      }),
      _ReportItem('تفاصيل فواتير البيع', 'كل الفواتير مع المتبقي', Icons.receipt_long_rounded, () async {
        final now = DateTime.now();
        return repo.salesDetail(from: startOfMonth(now), to: now);
      }),
      _ReportItem('تفاصيل فواتير الشراء', 'مشتريات الفترة والمتبقي للموردين',
          Icons.shopping_bag_outlined, () async {
        final now = DateTime.now();
        return repo.purchasesDetail(from: startOfMonth(now), to: now);
      }),
      _ReportItem('المبيعات حسب الصنف', 'الكميات والإيراد وهامش الربح', Icons.category_rounded, () async {
        final now = DateTime.now();
        return repo.salesByProduct(from: startOfMonth(now), to: now);
      }),
      _ReportItem('المبيعات حسب العميل', 'ترتيب العملاء بالمبيعات', Icons.people_rounded, () async {
        final now = DateTime.now();
        return repo.salesByCustomer(from: startOfMonth(now), to: now);
      }),
      _ReportItem('أرصدة المخزون', 'الكميات والقيمة بالتكلفة', Icons.inventory_2_rounded,
          () => repo.stockReport()),
      _ReportItem('أصناف تحت حد الطلب', 'تحتاج إعادة شراء', Icons.trending_down_rounded,
          () => repo.lowStockReport()),
      _ReportItem('تشغيلات قريبة الانتهاء', 'حسب أيام التنبيه', Icons.event_busy_rounded,
          () => repo.expiryReport()),
      _ReportItem('أعمار الديون', 'مستحقات العملاء بالفترات', Icons.schedule_rounded,
          () => repo.receivablesAging()),
      _ReportItem('المصروفات', 'مصروفات حسب التصنيف', Icons.payments_rounded, () async {
        final now = DateTime.now();
        return repo.expensesReport(from: startOfMonth(now), to: now);
      }),
      _ReportItem('الأرباح والخسائر', 'تقديري: مبيعات - تكلفة - مصروفات',
          Icons.assessment_rounded, () async {
        final now = DateTime.now();
        return repo.profitReport(from: startOfMonth(now), to: now);
      }),
    ];
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        AppCard(
          color: C.navy,
          child: Row(
            children: [
              const Icon(Icons.bar_chart_rounded, color: C.gold, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('التقارير',
                        style: TextStyle(
                            color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
                    Text('كل تقرير قابل للمشاركة PDF أو Excel',
                        style: TextStyle(color: const Color(0xFFB9C4D2), fontSize: 11.5)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ...items.map(
          (r) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppCard(
              onTap: () async {
                final table = await r.builder();
                if (!context.mounted) return;
                pushPage(context, SimpleReportPage(table: table));
              },
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: C.goldSoft,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(r.icon, size: 18, color: C.navy),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.title, style: kTitleStyle),
                        Text(r.subtitle, style: kMutedStyle),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_left_rounded, color: C.muted),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ReportItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final Future<ReportTable> Function() builder;
  _ReportItem(this.title, this.subtitle, this.icon, this.builder);
}

class SimpleReportPage extends StatelessWidget {
  final ReportTable table;
  const SimpleReportPage({super.key, required this.table});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(table.title),
        actions: [
          IconButton(
            tooltip: 'Excel',
            icon: const Icon(Icons.grid_on_rounded),
            onPressed: () => shareReportExcel(context, table, scope.settings),
          ),
          IconButton(
            tooltip: 'PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () => shareReportPdf(context, table, scope.settings),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(table.title, style: kTitleStyle),
                      if (table.subtitle.isNotEmpty) Text(table.subtitle, style: kMutedStyle),
                    ],
                  ),
                ),
                Text('${table.rows.length} سجل', style: kMutedStyle),
              ],
            ),
          ),
          Expanded(
            child: table.rows.isEmpty
                ? const EmptyState(message: 'لا توجد بيانات في هذه الفترة')
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                      child: DataTable(
                        headingRowColor: WidgetStateProperty.all(C.goldSoft),
                        columnSpacing: 18,
                        headingTextStyle: const TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: C.navy,
                        ),
                        dataTextStyle: const TextStyle(fontFamily: 'Tajawal', fontSize: 12),
                        columns: table.headers
                            .map((h) => DataColumn(label: Text(h)))
                            .toList(),
                        rows: [
                          ...table.rows.asMap().entries.map(
                                (e) => DataRow(
                                  color: WidgetStateProperty.all(
                                      e.key.isEven ? C.white : C.bg),
                                  cells: e.value
                                      .asMap()
                                      .entries
                                      .map((c) => DataCell(Text(
                                            c.value,
                                            style: TextStyle(
                                              fontWeight: table.numericColumns.contains(c.key)
                                                  ? FontWeight.w600
                                                  : FontWeight.w400,
                                            ),
                                          )))
                                      .toList(),
                                ),
                              ),
                          if (table.totals != null)
                            DataRow(
                              color: WidgetStateProperty.all(C.navy.withValues(alpha: 0.06)),
                              cells: table.totals!
                                  .map((t) => DataCell(Text(
                                        t,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700, color: C.navy),
                                      )))
                                  .toList(),
                            ),
                        ],
                      ),
                    ),
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => shareReportExcel(context, table, scope.settings),
                      icon: const Icon(Icons.grid_on_rounded, size: 18),
                      label: const Text('Excel'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => shareReportPdf(context, table, scope.settings),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                      label: const Text('PDF'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AuditPage extends StatelessWidget {
  const AuditPage({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.repoOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('سجل التدقيق')),
      body: FutureBuilder<List<AuditEntry>>(
        future: repo.auditLog(limit: 300),
        builder: (context, snap) {
          final list = snap.data ?? const <AuditEntry>[];
          if (list.isEmpty) return const EmptyState(message: 'لا توجد عمليات مسجلة');
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final e = list[i];
              return ListTile(
                dense: true,
                leading: const Icon(Icons.history_rounded, size: 18, color: C.muted),
                title: Text('${e.entityType} - ${e.action}',
                    style: const TextStyle(fontSize: 13)),
                subtitle: Text(fmtDateTimeAr(e.date), style: kMutedStyle),
              );
            },
          );
        },
      ),
    );
  }
}
