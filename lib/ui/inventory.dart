import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/models.dart';
import '../core/repo_reports.dart';
import '../core/repo_stock.dart';
import '../main.dart';
import 'documents.dart';
import 'reports.dart';
import 'theme.dart';
import 'widgets.dart';

class InventoryPage extends StatefulWidget {
  const InventoryPage({super.key});

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  int? _warehouseId;
  final _search = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return FutureBuilder<List<Warehouse>>(
      future: scope.repo.warehouses(),
      builder: (context, whSnap) {
        final warehouses = whSnap.data ?? const <Warehouse>[];
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Row(
                children: [
                  Expanded(
                    child: PickerTile(
                      label: 'المخزن',
                      value: _warehouseId == null
                          ? 'كل المخازن'
                          : warehouses
                              .firstWhere((w) => w.id == _warehouseId,
                                  orElse: () => warehouses.first)
                              .name,
                      onTap: () async {
                        final picked = await showModalBottomSheet<Object>(
                          context: context,
                          builder: (c) => SafeArea(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ListTile(
                                  title: const Text('كل المخازن'),
                                  onTap: () => Navigator.pop(c, 0),
                                ),
                                ...warehouses.map(
                                  (w) => ListTile(
                                    title: Text(w.name),
                                    onTap: () => Navigator.pop(c, w.id!),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                        if (picked != null) {
                          setState(() => _warehouseId = (picked as int) == 0 ? null : picked);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: C.navy, foregroundColor: C.gold),
                    onPressed: () => pushPage(context, const LotsPage()),
                    icon: const Icon(Icons.qr_code_2_rounded),
                    tooltip: 'التشغيلات',
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => openDocumentEditor(context, DocType.transfer),
                      icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                      label: const Text('تحويل مخزني'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => openDocumentEditor(context, DocType.adjustment),
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      label: const Text('تسوية جرد'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: SearchField(
                controller: _search,
                hint: 'بحث عن صنف في المخزون',
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: StockBalancesBody(warehouseId: _warehouseId, search: _search.text)),
          ],
        );
      },
    );
  }
}

class StockBalancesPage extends StatefulWidget {
  const StockBalancesPage({super.key});

  @override
  State<StockBalancesPage> createState() => _StockBalancesPageState();
}

class _StockBalancesPageState extends State<StockBalancesPage> {
  final _search = TextEditingController();
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('أرصدة المخزون')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SearchField(
              controller: _search,
              hint: 'بحث',
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(child: StockBalancesBody(search: _search.text)),
        ],
      ),
    );
  }
}

class StockBalancesBody extends StatelessWidget {
  final int? warehouseId;
  final String search;
  const StockBalancesBody({super.key, this.warehouseId, this.search = ''});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return FutureBuilder<List<BalanceRow>>(
      future: scope.repo.balances(warehouseId: warehouseId, search: search),
      builder: (context, snap) {
        final list = snap.data ?? const <BalanceRow>[];
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (list.isEmpty) {
          return const EmptyState(
            icon: Icons.inventory_2_outlined,
            message: 'لا يوجد رصيد مخزون بعد.\nأضف فاتورة شراء أولاً.',
          );
        }
        final totalValue = list.fold<int>(0, (s, b) => s + b.value);
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: AppCard(
                color: C.navy,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.inventory_rounded, color: C.gold, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      '${list.length} سطر - قيمة المخزون',
                      style: const TextStyle(color: Colors.white, fontSize: 12.5),
                    ),
                    const Spacer(),
                    Text(
                      moneyText(totalValue),
                      style: const TextStyle(
                          color: C.gold, fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final b = list[i];
                  final low = b.minQty > 0 && b.qtyBase <= b.minQty;
                  return AppCard(
                    onTap: () => pushPage(context, ProductCardPage(productId: b.productId)),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(b.productName,
                                  style:
                                      const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(
                                '${b.productCode} - ${b.warehouseName}'
                                '${b.lotNumber.isEmpty ? '' : ' - تشغيلة ${b.lotNumber}'}',
                                style: kMutedStyle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${fmtQty(b.qtyBase)} ${b.unitName}',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: low ? C.orange : C.navy,
                              ),
                            ),
                            Text(moneyText(b.value),
                                style: const TextStyle(fontSize: 11, color: C.muted)),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class ProductCardPage extends StatefulWidget {
  final int productId;
  const ProductCardPage({super.key, required this.productId});

  @override
  State<ProductCardPage> createState() => _ProductCardPageState();
}

class _ProductCardPageState extends State<ProductCardPage> {
  @override
  Widget build(BuildContext context) {
    final repo = AppScope.repoOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('كارت الصنف')),
      body: FutureBuilder<Product?>(
        future: repo.product(widget.productId),
        builder: (context, snap) {
          final p = snap.data;
          if (p == null) return const Center(child: CircularProgressIndicator());
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              AppCard(
                child: Column(
                  children: [
                    InfoRow('الصنف', p.name),
                    InfoRow('الكود', p.code),
                    InfoRow('الباركود', p.barcode ?? '-'),
                    InfoRow('الوحدة', p.baseUnitName),
                    InfoRow('المتاح', '${fmtQty(p.onHand)} ${p.baseUnitName}'),
                    InfoRow('متوسط التكلفة', moneyText(p.avgCost)),
                    InfoRow('سعر القطاعي', moneyText(p.retailPrice)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const SectionHeader(title: 'حركة الصنف'),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () async {
                      final table = await repo.productCardReport(widget.productId);
                      if (!context.mounted) return;
                      pushPage(context, SimpleReportPage(table: table));
                    },
                    icon: const Icon(Icons.table_chart_outlined, size: 18),
                    label: const Text('تقرير'),
                  ),
                ],
              ),
              FutureBuilder<List<MovementRow>>(
                future: repo.productCard(widget.productId),
                builder: (context, snap2) {
                  final moves = (snap2.data ?? const <MovementRow>[]).reversed.toList();
                  if (moves.isEmpty) {
                    return const AppCard(child: Text('لا توجد حركات', style: kMutedStyle));
                  }
                  return Column(
                    children: moves
                        .map(
                          (m) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: AppCard(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              child: Row(
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: m.qtyIn > 0
                                          ? C.green.withValues(alpha: 0.10)
                                          : C.red.withValues(alpha: 0.10),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      m.qtyIn > 0
                                          ? Icons.south_west_rounded
                                          : Icons.north_east_rounded,
                                      size: 17,
                                      color: m.qtyIn > 0 ? C.green : C.red,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('${m.typeLabel} - ${m.docNo}',
                                            style: const TextStyle(
                                                fontSize: 12.5, fontWeight: FontWeight.w600)),
                                        Text(
                                          '${fmtDate(m.date)} - ${m.warehouseName}',
                                          style: kMutedStyle,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${m.qtyIn > 0 ? '+' : '-'}${fmtQty(m.qtyIn > 0 ? m.qtyIn : m.qtyOut)}',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: m.qtyIn > 0 ? C.green : C.red,
                                        ),
                                      ),
                                      Text('رصيد ${fmtQty(m.balanceAfter)}',
                                          style: const TextStyle(fontSize: 10.5, color: C.muted)),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class LotsPage extends StatelessWidget {
  const LotsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.repoOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('التشغيلات وتواريخ الانتهاء')),
      body: FutureBuilder<List<BalanceRow>>(
        future: repo.expiringLots(days: 365),
        builder: (context, snap) {
          final list = snap.data ?? const <BalanceRow>[];
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.event_available_rounded,
              message: 'لا توجد تشغيلات مسجلة أو قريبة الانتهاء',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final b = list[i];
              final expired = b.expiryDate != null && b.expiryDate!.isBefore(DateTime.now());
              return AppCard(
                child: Row(
                  children: [
                    Icon(
                      expired ? Icons.dangerous_outlined : Icons.event_busy_rounded,
                      color: expired ? C.red : C.orange,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(b.productName,
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                          Text(
                            'تشغيلة ${b.lotNumber} - ${b.warehouseName}',
                            style: kMutedStyle,
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          b.expiryDate == null ? '' : fmtDate(b.expiryDate!),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: expired ? C.red : C.orange,
                          ),
                        ),
                        Text('${fmtQty(b.qtyBase)} ${b.unitName}',
                            style: const TextStyle(fontSize: 11, color: C.muted)),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
