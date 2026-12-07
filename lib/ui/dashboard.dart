import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/models.dart';
import '../core/repo_reports.dart';
import '../main.dart';
import 'documents.dart';
import 'inventory.dart';
import 'theme.dart';
import 'widgets.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return FutureBuilder<DashboardData>(
      future: scope.repo.dashboard(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final d = snap.data!;
        return RefreshIndicator(
          onRefresh: () async => scope.refresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
            children: [
              Row(
                children: [
                  Expanded(
                    child: KpiTile(
                      label: 'مبيعات اليوم',
                      value: moneyText(d.todaySales),
                      icon: Icons.trending_up_rounded,
                      color: C.green,
                      hint: '${d.todayInvoices} فاتورة',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: KpiTile(
                      label: 'مشتريات اليوم',
                      value: moneyText(d.todayPurchases),
                      icon: Icons.shopping_cart_outlined,
                      color: C.navy,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: KpiTile(
                      label: 'قيمة المخزون',
                      value: moneyText(d.stockValue),
                      icon: Icons.inventory_2_outlined,
                      color: C.gold,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: KpiTile(
                      label: 'مستحقات العملاء',
                      value: moneyText(d.receivables),
                      icon: Icons.account_balance_outlined,
                      color: d.receivables > 0 ? C.orange : C.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: KpiTile(
                      label: 'رصيد الخزينة',
                      value: moneyText(d.cashBalance),
                      icon: Icons.account_balance_wallet_outlined,
                      color: C.navy,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: KpiTile(
                      label: 'مبيعات الشهر',
                      value: moneyText(d.monthSales),
                      icon: Icons.calendar_month_outlined,
                      color: C.green,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const SectionHeader(title: 'مبيعات آخر 7 أيام', icon: Icons.show_chart_rounded),
              AppCard(
                padding: const EdgeInsets.fromLTRB(10, 14, 10, 8),
                child: SizedBox(
                  height: 130,
                  child: _SalesChart(points: d.last7Days),
                ),
              ),
              const SizedBox(height: 16),
              const SectionHeader(title: 'إجراءات سريعة', icon: Icons.bolt_rounded),
              Row(
                children: [
                  Expanded(
                    child: _QuickAction(
                      label: 'فاتورة بيع',
                      icon: Icons.point_of_sale_rounded,
                      onTap: () => openDocumentEditor(context, DocType.salesInvoice),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _QuickAction(
                      label: 'فاتورة شراء',
                      icon: Icons.shopping_bag_outlined,
                      onTap: () => openDocumentEditor(context, DocType.purchaseInvoice),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _QuickAction(
                      label: 'عرض سعر',
                      icon: Icons.request_quote_outlined,
                      onTap: () => openDocumentEditor(context, DocType.quotation),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SectionHeader(
                title: 'تنبيهات المخزون',
                icon: Icons.warning_amber_rounded,
                actionLabel: 'الأرصدة',
                onAction: () => pushPage(context, const StockBalancesPage()),
              ),
              AppCard(
                child: Column(
                  children: [
                    if (d.lowStock.isEmpty && d.expiring.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Text('لا توجد تنبيهات حالياً', style: kMutedStyle),
                      ),
                    ...d.lowStock.take(3).map(
                          (b) => _AlertRow(
                            icon: Icons.trending_down_rounded,
                            color: C.orange,
                            title: b.productName,
                            subtitle: 'تحت حد الطلب - المتاح ${fmtQty(b.qtyBase)} ${b.unitName}',
                          ),
                        ),
                    ...d.expiring.take(3).map(
                          (b) => _AlertRow(
                            icon: Icons.event_busy_rounded,
                            color: C.red,
                            title: b.productName,
                            subtitle:
                                'تشغيلة ${b.lotNumber} تنتهي ${b.expiryDate == null ? '' : fmtDate(b.expiryDate!)}',
                          ),
                        ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SectionHeader(
                title: 'آخر المستندات',
                icon: Icons.receipt_long_rounded,
                actionLabel: 'الكل',
                onAction: () => openDocumentList(context, DocType.salesInvoice),
              ),
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: d.recentDocs.isEmpty
                      ? [
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text('لم تُسجّل مستندات بعد', style: kMutedStyle),
                          )
                        ]
                      : d.recentDocs
                          .map(
                            (doc) => ListTile(
                              dense: true,
                              title: Text(
                                '${doc.type.label} ${doc.docNo}',
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                '${doc.partyName.isEmpty ? doc.warehouseName : doc.partyName} - ${fmtDate(doc.docDate)}',
                                style: const TextStyle(fontSize: 11.5, color: C.muted),
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(moneyText(doc.grandTotal), style: kMoneyStyle),
                                  StatusChip(doc.status),
                                ],
                              ),
                              onTap: () => openDocumentEditor(context, doc.type, documentId: doc.id),
                            ),
                          )
                          .toList(),
                ),
              ),
              const SizedBox(height: 16),
              SectionHeader(title: 'أفضل الأصناف هذا الشهر', icon: Icons.star_outline_rounded),
              AppCard(
                child: Column(
                  children: d.topProducts.isEmpty
                      ? [const Text('لا توجد مبيعات هذا الشهر', style: kMutedStyle)]
                      : d.topProducts
                          .map(
                            (p) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(p.name, style: const TextStyle(fontSize: 13)),
                                  ),
                                  Text(
                                    '${fmtQty(p.qty)}',
                                    style: const TextStyle(fontSize: 12, color: C.muted),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(moneyText(p.total), style: kMoneyStyle),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _QuickAction extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  const _QuickAction({required this.label, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: C.navy,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, color: C.gold, size: 24),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 12.5)),
          ],
        ),
      ),
    );
  }
}

class _AlertRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  const _AlertRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                Text(subtitle, style: const TextStyle(fontSize: 11, color: C.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SalesChart extends StatelessWidget {
  final List<DayPoint> points;
  const _SalesChart({required this.points});

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const SizedBox.shrink();
    return CustomPaint(
      painter: _ChartPainter(points),
      child: const SizedBox.expand(),
    );
  }
}

class _ChartPainter extends CustomPainter {
  final List<DayPoint> points;
  _ChartPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    final maxV = points.fold<int>(0, (m, p) => p.sales > m ? p.sales : m);
    final maxVal = maxV == 0 ? 1 : maxV;
    final barW = (size.width - 8) / points.length;
    final textPainter = TextPainter(textDirection: TextDirection.rtl);
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final h = (p.sales / maxVal) * (size.height - 26);
      final x = size.width - (i + 1) * barW + 4;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, size.height - 18 - h, barW - 10, h < 2 ? 2 : h),
        const Radius.circular(5),
      );
      final paint = Paint()
        ..color = i == points.length - 1 ? C.gold : C.navy.withValues(alpha: 0.75);
      canvas.drawRRect(rect, paint);
      textPainter.text = TextSpan(
        text: fmtMonthDay(p.day),
        style: const TextStyle(fontSize: 9, color: C.muted, fontFamily: 'Tajawal'),
      );
      textPainter.layout();
      textPainter.paint(canvas, Offset(x + (barW - 10 - textPainter.width) / 2, size.height - 14));
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter oldDelegate) => true;
}
