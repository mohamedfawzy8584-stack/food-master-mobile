import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/models.dart';
import '../core/repo.dart';
import '../core/repo_cash.dart';
import '../core/repo_reports.dart';
import '../main.dart';
import 'reports.dart';
import 'theme.dart';
import 'widgets.dart';

class CashPage extends StatefulWidget {
  const CashPage({super.key});

  @override
  State<CashPage> createState() => _CashPageState();
}

class _CashPageState extends State<CashPage> {
  bool _receipts = true;

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.repoOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('الخزينة والسندات')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.gold,
        foregroundColor: C.navy,
        onPressed: () => pushPage(context, PaymentEditorPage(direction: _receipts ? 'receipt' : 'payment')),
        icon: const Icon(Icons.add_rounded),
        label: Text(_receipts ? 'سند قبض' : 'سند صرف'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
        children: [
          FutureBuilder<List<CashAccount>>(
            future: repo.cashAccounts(),
            builder: (context, snap) {
              final accounts = snap.data ?? const <CashAccount>[];
              final total = accounts.fold<int>(0, (s, a) => s + a.balance);
              return AppCard(
                color: C.navy,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('إجمالي أرصدة الخزائن',
                        style: TextStyle(color: Color(0xFFB9C4D2), fontSize: 12)),
                    const SizedBox(height: 4),
                    Text(
                      moneyText(total),
                      style: const TextStyle(
                          color: C.gold, fontSize: 22, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    ...accounts.map(
                      (a) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Icon(
                              a.accountType == 'bank'
                                  ? Icons.account_balance_outlined
                                  : Icons.payments_outlined,
                              size: 15,
                              color: const Color(0xFFB9C4D2),
                            ),
                            const SizedBox(width: 6),
                            Text(a.name,
                                style: const TextStyle(color: Colors.white, fontSize: 12.5)),
                            const Spacer(),
                            Text(moneyText(a.balance),
                                style: const TextStyle(color: Colors.white, fontSize: 12.5)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('سندات قبض')),
              ButtonSegment(value: false, label: Text('سندات صرف')),
            ],
            selected: {_receipts},
            onSelectionChanged: (s) => setState(() => _receipts = s.first),
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<PaymentRecord>>(
            future: repo.payments(direction: _receipts ? 'receipt' : 'payment'),
            builder: (context, snap) {
              final list = snap.data ?? const <PaymentRecord>[];
              if (list.isEmpty) {
                return AppCard(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Text(_receipts ? 'لا توجد سندات قبض' : 'لا توجد سندات صرف',
                          style: kMutedStyle),
                    ),
                  ),
                );
              }
              return Column(
                children: list
                    .map(
                      (p) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${p.paymentNo} - ${p.partyName}',
                                        style: const TextStyle(
                                            fontSize: 13, fontWeight: FontWeight.w700)),
                                    Text(
                                      '${fmtDate(p.paymentDate)} - ${p.cashAccountName}',
                                      style: kMutedStyle,
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    moneyText(p.amount),
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: p.direction == 'receipt' ? C.green : C.red,
                                    ),
                                  ),
                                  StatusChip(p.status),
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
      ),
    );
  }
}

class PaymentEditorPage extends StatefulWidget {
  final String direction;
  const PaymentEditorPage({super.key, required this.direction});

  @override
  State<PaymentEditorPage> createState() => _PaymentEditorPageState();
}

class _PaymentEditorPageState extends State<PaymentEditorPage> {
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  final _notes = TextEditingController();
  DateTime _date = DateTime.now();
  Party? _party;
  CashAccount? _account;
  List<DocumentHeader> _openDocs = const [];
  final Map<int, int> _allocations = {};
  bool _loading = true;

  bool _started = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _init();
  }

  Future<void> _init() async {
    final repo = AppScope.repoOf(context);
    final accounts = await repo.cashAccounts();
    _account = accounts.isEmpty ? null : accounts.first;
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.repoOf(context);
    final isReceipt = widget.direction == 'receipt';
    if (_loading) {
      return Scaffold(appBar: AppBar(title: const Text('سند')), body: const Center(child: CircularProgressIndicator()));
    }
    final allocatedTotal = _allocations.values.fold<int>(0, (s, v) => s + v);
    return Scaffold(
      appBar: AppBar(title: Text(isReceipt ? 'سند قبض' : 'سند صرف')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          AppCard(
            child: Column(
              children: [
                PickerTile(
                  label: 'التاريخ',
                  value: fmtDate(_date),
                  onTap: () async {
                    final d = await pickDate(context, _date);
                    if (d != null) setState(() => _date = d);
                  },
                ),
                const SizedBox(height: 8),
                PickerTile(
                  label: isReceipt ? 'العميل' : 'المورد',
                  value: _party?.name ?? 'اختر',
                  onTap: () async {
                    final list = await repo.parties(isReceipt ? 'customer' : 'supplier');
                    if (!mounted) return;
                    final picked = await showModalBottomSheet<Party>(
                      context: context,
                      builder: (c) => SafeArea(
                        child: ListView(
                          shrinkWrap: true,
                          children: list
                              .map((p) => ListTile(
                                    title: Text(p.name),
                                    subtitle: Text('رصيد ${moneyText(p.balance)}',
                                        style: kMutedStyle),
                                    onTap: () => Navigator.pop(c, p),
                                  ))
                              .toList(),
                        ),
                      ),
                    );
                    if (picked == null) return;
                    final docs = await repo.openInvoices(
                      isReceipt ? 'customer' : 'supplier',
                      picked.id!,
                    );
                    setState(() {
                      _party = picked;
                      _openDocs = docs;
                      _allocations.clear();
                    });
                  },
                ),
                const SizedBox(height: 8),
                PickerTile(
                  label: 'الخزينة',
                  value: _account?.name ?? 'اختر',
                  onTap: () async {
                    final accounts = await repo.cashAccounts();
                    if (!mounted) return;
                    final picked = await showModalBottomSheet<CashAccount>(
                      context: context,
                      builder: (c) => SafeArea(
                        child: ListView(
                          shrinkWrap: true,
                          children: accounts
                              .map((a) => ListTile(
                                    title: Text(a.name),
                                    subtitle: Text(moneyText(a.balance), style: kMutedStyle),
                                    onTap: () => Navigator.pop(c, a),
                                  ))
                              .toList(),
                        ),
                      ),
                    );
                    if (picked != null) setState(() => _account = picked);
                  },
                ),
                const SizedBox(height: 8),
                AmountField(controller: _amount, label: 'المبلغ', icon: Icons.payments_outlined),
                const SizedBox(height: 8),
                TextField(
                  controller: _reference,
                  decoration: const InputDecoration(labelText: 'رقم مرجعي (اختياري)'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_party != null && _openDocs.isNotEmpty) ...[
            const SectionHeader(title: 'تخصيص على الفواتير المفتوحة'),
            ..._openDocs.map(
              (d) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(d.docNo,
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600)),
                            Text('متبقي ${moneyText(d.remaining)}', style: kMutedStyle),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 110,
                        child: TextField(
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(hintText: '0.00', isDense: true),
                          onChanged: (v) => setState(() {
                            final val = parseMoney(v);
                            if (val <= 0) {
                              _allocations.remove(d.id);
                            } else {
                              _allocations[d.id!] = val;
                            }
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: MoneyRow('إجمالي التخصيص', moneyText(allocatedTotal)),
            ),
          ],
          const SizedBox(height: 8),
          AppCard(
            child: TextField(
              controller: _notes,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'ملاحظات'),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () async {
              if (_party == null) {
                toast(context, 'اختر ${isReceipt ? 'العميل' : 'المورد'}', error: true);
                return;
              }
              if (_account == null) {
                toast(context, 'اختر الخزينة', error: true);
                return;
              }
              try {
                await repo.savePayment(
                  direction: widget.direction,
                  partyType: isReceipt ? 'customer' : 'supplier',
                  partyId: _party!.id!,
                  date: _date,
                  cashAccountId: _account!.id!,
                  amount: parseMoney(_amount.text),
                  referenceNo: _reference.text,
                  notes: _notes.text,
                  allocations: _allocations,
                );
                if (!context.mounted) return;
                AppScope.of(context).refresh();
                toast(context, 'تم ترحيل السند');
                Navigator.pop(context);
              } on ValidationException catch (e) {
                if (context.mounted) toast(context, e.message, error: true);
              }
            },
            icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
            label: const Text('ترحيل السند'),
          ),
        ],
      ),
    );
  }
}

class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key});

  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  @override
  Widget build(BuildContext context) {
    final repo = AppScope.repoOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('المصروفات')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.gold,
        foregroundColor: C.navy,
        onPressed: () => _addExpense(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('مصروف جديد'),
      ),
      body: FutureBuilder<List<ExpenseRecord>>(
        future: repo.expenses(),
        builder: (context, snap) {
          final list = snap.data ?? const <ExpenseRecord>[];
          if (list.isEmpty) {
            return const EmptyState(icon: Icons.payments_outlined, message: 'لا توجد مصروفات مسجلة');
          }
          final total = list.where((e) => e.status == DocStatus.posted).fold<int>(0, (s, e) => s + e.amount);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: AppCard(
                  color: C.navy,
                  child: Row(
                    children: [
                      const Text('إجمالي المصروفات',
                          style: TextStyle(color: Colors.white, fontSize: 13)),
                      const Spacer(),
                      Text(moneyText(total),
                          style: const TextStyle(
                              color: C.gold, fontSize: 16, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final e = list[i];
                    return AppCard(
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(e.description,
                                    style: const TextStyle(
                                        fontSize: 13, fontWeight: FontWeight.w600)),
                                Text('${e.expenseNo} - ${fmtDate(e.expenseDate)}',
                                    style: kMutedStyle),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(moneyText(e.amount),
                                  style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: C.red)),
                              StatusChip(e.status),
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
      ),
    );
  }

  Future<void> _addExpense(BuildContext context) async {
    final repo = AppScope.repoOf(context);
    final cats = await repo.expenseCategories();
    final accounts = await repo.cashAccounts();
    final desc = TextEditingController();
    final amount = TextEditingController();
    final notes = TextEditingController();
    DateTime date = DateTime.now();
    int? categoryId = cats.isEmpty ? null : cats.first.id;
    int? accountId = accounts.isEmpty ? null : accounts.first.id;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('مصروف جديد', style: kTitleStyle),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: desc, decoration: const InputDecoration(labelText: 'البيان *')),
                const SizedBox(height: 8),
                AmountField(controller: amount, label: 'المبلغ *'),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: categoryId,
                  decoration: const InputDecoration(labelText: 'التصنيف'),
                  items: cats
                      .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                      .toList(),
                  onChanged: (v) => setLocal(() => categoryId = v),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: accountId,
                  decoration: const InputDecoration(labelText: 'الخزينة'),
                  items: accounts
                      .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                      .toList(),
                  onChanged: (v) => setLocal(() => accountId = v),
                ),
                const SizedBox(height: 8),
                TextField(controller: notes, decoration: const InputDecoration(labelText: 'ملاحظات')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () async {
                try {
                  await repo.saveExpense(
                    date: date,
                    categoryId: categoryId,
                    cashAccountId: accountId ?? 0,
                    description: desc.text,
                    amount: parseMoney(amount.text),
                    notes: notes.text,
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  if (context.mounted) setState(() {});
                } on ValidationException catch (e) {
                  if (ctx.mounted) toast(ctx, e.message, error: true);
                }
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }
}

class StatementPickerPage extends StatelessWidget {
  const StatementPickerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.repoOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('كشف حساب')),
      body: FutureBuilder<List<Party>>(
        future: Future.wait([
          repo.parties('customer'),
          repo.parties('supplier'),
        ]).then((v) => [...v[0], ...v[1]]),
        builder: (context, snap) {
          final list = snap.data ?? const <Party>[];
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final p = list[i];
              return ListTile(
                title: Text(p.name),
                subtitle: Text('${p.type == 'customer' ? 'عميل' : 'مورد'} - ${moneyText(p.balance)}',
                    style: kMutedStyle),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () async {
                  final table = await repo.partyStatement(p.type, p.id!);
                  if (!context.mounted) return;
                  pushPage(context, SimpleReportPage(table: table));
                },
              );
            },
          );
        },
      ),
    );
  }
}
