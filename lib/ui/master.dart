import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/models.dart';
import '../core/repo.dart';
import '../main.dart';
import 'scanner.dart';
import 'inventory.dart';
import 'theme.dart';
import 'widgets.dart';

class ProductsPage extends StatefulWidget {
  const ProductsPage({super.key});

  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  final _search = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.repoOf(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('الأصناف'),
        actions: [
          IconButton(
            tooltip: 'قراءة باركود بالكاميرا',
            icon: const Icon(Icons.qr_code_scanner_rounded),
            onPressed: () async {
              final code = await scanBarcode(context);
              if (code == null || !mounted) return;
              final p = await repo.productByBarcode(code);
              if (!mounted) return;
              if (p == null) {
                toast(context, 'الباركود $code غير مسجل في الأصناف', error: true);
                return;
              }
              pushPage(context, ProductEditPage(product: p));
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.gold,
        foregroundColor: C.navy,
        onPressed: () => pushPage(context, const ProductEditPage()),
        icon: const Icon(Icons.add_rounded),
        label: const Text('صنف جديد'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SearchField(
              controller: _search,
              hint: 'بحث بالاسم أو الكود أو الباركود',
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Product>>(
              future: repo.products(search: _search.text),
              builder: (context, snap) {
                final list = snap.data ?? const <Product>[];
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (list.isEmpty) {
                  return const EmptyState(
                    icon: Icons.local_grocery_store_outlined,
                    message: 'لا توجد أصناف. ابدأ بإضافة صنف.',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final p = list[i];
                    return AppCard(
                      onTap: () => pushPage(context, ProductEditPage(product: p)),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: p.isActive ? C.goldSoft : C.line,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Icon(Icons.local_grocery_store_outlined,
                                size: 19, color: p.isActive ? C.navy : C.muted),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p.name,
                                    style: const TextStyle(
                                        fontSize: 13.5, fontWeight: FontWeight.w700)),
                                const SizedBox(height: 2),
                                Text(
                                  '${p.code}${p.barcode == null || p.barcode!.isEmpty ? '' : ' - ${p.barcode}'}'
                                  '${p.categoryName.isEmpty ? '' : ' - ${p.categoryName}'}',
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
                              Text(moneyText(p.retailPrice), style: kMoneyStyle),
                              Text(
                                'متاح ${fmtQty(p.onHand)} ${p.baseUnitName}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: p.minQty > 0 && p.onHand <= p.minQty ? C.orange : C.muted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class ProductEditPage extends StatefulWidget {
  final Product? product;
  const ProductEditPage({super.key, this.product});

  @override
  State<ProductEditPage> createState() => _ProductEditPageState();
}

class _ProductEditPageState extends State<ProductEditPage> {
  final _code = TextEditingController();
  final _barcode = TextEditingController();
  final _name = TextEditingController();
  final _altName = TextEditingController();
  final _brand = TextEditingController();
  final _purchase = TextEditingController();
  final _retail = TextEditingController();
  final _wholesale = TextEditingController();
  final _minQty = TextEditingController();
  final _reorderQty = TextEditingController();
  final _tax = TextEditingController();
  int? _categoryId;
  int? _baseUnitId;
  bool _trackExpiry = false;
  bool _active = true;
  bool _loading = true;
  List<Category> _categories = const [];
  List<Unit> _units = const [];
  List<ProductUnit> _productUnits = const [];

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
    _categories = await repo.categories();
    _units = await repo.units();
    final p = widget.product;
    if (p != null) {
      _code.text = p.code;
      _barcode.text = p.barcode ?? '';
      _name.text = p.name;
      _altName.text = p.altName;
      _brand.text = p.brand;
      _purchase.text = (p.purchasePrice / 100).toStringAsFixed(2);
      _retail.text = (p.retailPrice / 100).toStringAsFixed(2);
      _wholesale.text = (p.wholesalePrice / 100).toStringAsFixed(2);
      _minQty.text = fmtQty(p.minQty);
      _reorderQty.text = fmtQty(p.reorderQty);
      _tax.text = p.defaultTaxRate.toStringAsFixed(0);
      _categoryId = p.categoryId;
      _baseUnitId = p.baseUnitId;
      _trackExpiry = p.trackExpiry;
      _active = p.isActive;
      _productUnits = await repo.productUnits(p.id!);
    } else {
      _baseUnitId = _units.isEmpty ? null : _units.first.id;
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.repoOf(context);
    if (_loading) {
      return Scaffold(appBar: AppBar(title: const Text('صنف')), body: const Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.product == null ? 'صنف جديد' : 'تعديل صنف'),
        actions: [
          if (widget.product != null)
            IconButton(
              tooltip: 'كارت الصنف',
              icon: const Icon(Icons.timeline_rounded),
              onPressed: () => pushPage(context, ProductCardPage(productId: widget.product!.id!)),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
        children: [
          AppCard(
            child: Column(
              children: [
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'اسم الصنف *'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _code,
                        decoration: const InputDecoration(labelText: 'الكود *'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _barcode,
                        decoration: const InputDecoration(labelText: 'الباركود'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: PickerTile(
                        label: 'التصنيف',
                        value: _categories
                                .where((c) => c.id == _categoryId)
                                .map((c) => c.name)
                                .firstOrNull ??
                            'بدون',
                        onTap: () async {
                          final c = await showModalBottomSheet<Category>(
                            context: context,
                            builder: (ctx) => SafeArea(
                              child: ListView(
                                shrinkWrap: true,
                                children: _categories
                                    .map((e) => ListTile(
                                          title: Text(e.name),
                                          onTap: () => Navigator.pop(ctx, e),
                                        ))
                                    .toList(),
                              ),
                            ),
                          );
                          if (c != null) setState(() => _categoryId = c.id);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: PickerTile(
                        label: 'الوحدة',
                        value: _units
                                .where((u) => u.id == _baseUnitId)
                                .map((u) => u.name)
                                .firstOrNull ??
                            'اختر',
                        onTap: () async {
                          final u = await showModalBottomSheet<Unit>(
                            context: context,
                            builder: (ctx) => SafeArea(
                              child: ListView(
                                shrinkWrap: true,
                                children: _units
                                    .map((e) => ListTile(
                                          title: Text(e.name),
                                          onTap: () => Navigator.pop(ctx, e),
                                        ))
                                    .toList(),
                              ),
                            ),
                          );
                          if (u != null) setState(() => _baseUnitId = u.id);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _altName,
                  decoration: const InputDecoration(labelText: 'اسم بديل (اختياري)'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: AmountField(controller: _purchase, label: 'سعر الشراء')),
                    const SizedBox(width: 8),
                    Expanded(child: AmountField(controller: _retail, label: 'سعر القطاعي')),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: AmountField(controller: _wholesale, label: 'سعر الجملة')),
                    const SizedBox(width: 8),
                    Expanded(child: AmountField(controller: _tax, label: 'ضريبة %')),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: QtyField(controller: _minQty, label: 'حد الطلب')),
                    const SizedBox(width: 8),
                    Expanded(child: QtyField(controller: _reorderQty, label: 'كمية إعادة الطلب')),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _trackExpiry,
                  onChanged: (v) => setState(() => _trackExpiry = v),
                  title: const Text('تتبع الصلاحية والتشغيلات', style: TextStyle(fontSize: 13.5)),
                  subtitle: const Text('لازم للصرف بنظام FEFO', style: kMutedStyle),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                  title: const Text('صنف نشط', style: TextStyle(fontSize: 13.5)),
                  subtitle: const Text('الإيقاف لا يحذف الحركات السابقة', style: kMutedStyle),
                ),
              ],
            ),
          ),
          if (widget.product != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const SectionHeader(title: 'وحدات الصنف وأسعارها'),
                const Spacer(),
                TextButton.icon(
                  onPressed: () async {
                    final u = await showModalBottomSheet<Unit>(
                      context: context,
                      builder: (ctx) => SafeArea(
                        child: ListView(
                          shrinkWrap: true,
                          children: _units
                              .map((e) => ListTile(
                                    title: Text(e.name),
                                    onTap: () => Navigator.pop(ctx, e),
                                  ))
                              .toList(),
                        ),
                      ),
                    );
                    if (u == null) return;
                    final factor = TextEditingController(text: '12');
                    final sale = TextEditingController();
                    await showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text('وحدة ${u.name}'),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            QtyField(controller: factor, label: 'معامل التحويل للوحدة الأساسية'),
                            const SizedBox(height: 8),
                            AmountField(controller: sale, label: 'سعر البيع'),
                          ],
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
                          FilledButton(
                            onPressed: () async {
                              await repo.saveProductUnit(ProductUnit(
                                productId: widget.product!.id!,
                                unitId: u.id!,
                                factorToBase: parseQty(factor.text),
                                salePrice: parseMoney(sale.text),
                              ));
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                              await _init();
                            },
                            child: const Text('حفظ'),
                          ),
                        ],
                      ),
                    );
                  },
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('إضافة وحدة'),
                ),
              ],
            ),
            AppCard(
              child: Column(
                children: _productUnits
                    .map(
                      (pu) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Text(pu.unitName, style: const TextStyle(fontSize: 13)),
                            const Spacer(),
                            Text('× ${fmtQty(pu.factorToBase)}',
                                style: const TextStyle(fontSize: 12, color: C.muted)),
                            const SizedBox(width: 12),
                            Text(moneyText(pu.salePrice), style: kMoneyStyle),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: () async {
              try {
                await repo.saveProduct(Product(
                  id: widget.product?.id,
                  code: _code.text,
                  barcode: _barcode.text,
                  name: _name.text,
                  altName: _altName.text,
                  brand: _brand.text,
                  categoryId: _categoryId,
                  baseUnitId: _baseUnitId,
                  purchasePrice: parseMoney(_purchase.text),
                  retailPrice: parseMoney(_retail.text),
                  wholesalePrice: parseMoney(_wholesale.text),
                  minQty: parseQty(_minQty.text),
                  reorderQty: parseQty(_reorderQty.text),
                  defaultTaxRate: parseQty(_tax.text),
                  trackExpiry: _trackExpiry,
                  isActive: _active,
                ));
                if (!context.mounted) return;
                AppScope.of(context).refresh();
                toast(context, 'تم حفظ الصنف');
                Navigator.pop(context);
              } on ValidationException catch (e) {
                if (context.mounted) toast(context, e.message, error: true);
              }
            },
            child: const Text('حفظ الصنف'),
          ),
        ),
      ),
    );
  }
}

class CategoriesUnitsPage extends StatefulWidget {
  const CategoriesUnitsPage({super.key});

  @override
  State<CategoriesUnitsPage> createState() => _CategoriesUnitsPageState();
}

class _CategoriesUnitsPageState extends State<CategoriesUnitsPage> {
  final _name = TextEditingController();
  final _symbol = TextEditingController();
  bool _unitsTab = false;

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.repoOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('التصنيفات والوحدات')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('التصنيفات')),
                ButtonSegment(value: true, label: Text('الوحدات')),
              ],
              selected: {_unitsTab},
              onSelectionChanged: (s) => setState(() => _unitsTab = s.first),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _name,
                    decoration: InputDecoration(
                      labelText: _unitsTab ? 'اسم الوحدة' : 'اسم التصنيف',
                    ),
                  ),
                ),
                if (_unitsTab) ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 90,
                    child: TextField(
                      controller: _symbol,
                      decoration: const InputDecoration(labelText: 'الرمز'),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                IconButton.filled(
                  style: IconButton.styleFrom(backgroundColor: C.navy, foregroundColor: C.gold),
                  onPressed: () async {
                    if (_name.text.trim().isEmpty) return;
                    if (_unitsTab) {
                      await repo.saveUnit(Unit(name: _name.text.trim(), symbol: _symbol.text));
                    } else {
                      await repo.saveCategory(Category(name: _name.text.trim()));
                    }
                    _name.clear();
                    _symbol.clear();
                    if (mounted) setState(() {});
                  },
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: FutureBuilder<List<Object>>(
              future: _unitsTab
                  ? repo.units().then((v) => v.cast<Object>())
                  : repo.categories().then((v) => v.cast<Object>()),
              builder: (context, snap) {
                final list = snap.data ?? const <Object>[];
                return ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final e = list[i];
                    final name = e is Unit ? e.name : (e as Category).name;
                    final sub = e is Unit ? e.symbol : '';
                    return ListTile(
                      dense: true,
                      title: Text(name, style: const TextStyle(fontSize: 13.5)),
                      subtitle: sub.isEmpty ? null : Text(sub, style: kMutedStyle),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class PartiesPage extends StatefulWidget {
  final String type;
  const PartiesPage({super.key, required this.type});

  @override
  State<PartiesPage> createState() => _PartiesPageState();
}

class _PartiesPageState extends State<PartiesPage> {
  final _search = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.repoOf(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.type == 'customer' ? 'العملاء' : 'الموردون')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.gold,
        foregroundColor: C.navy,
        onPressed: () => pushPage(context, PartyEditPage(type: widget.type)),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('جديد'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SearchField(
              controller: _search,
              hint: 'بحث بالاسم أو الكود أو الهاتف',
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Party>>(
              future: repo.parties(widget.type, search: _search.text),
              builder: (context, snap) {
                final list = snap.data ?? const <Party>[];
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (list.isEmpty) {
                  return EmptyState(
                    icon: Icons.people_outline,
                    message: widget.type == 'customer' ? 'لا يوجد عملاء بعد' : 'لا يوجد موردون بعد',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final p = list[i];
                    return AppCard(
                      onTap: () => pushPage(context, PartyEditPage(type: widget.type, party: p)),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: C.goldSoft,
                            child: Text(
                              p.name.isEmpty ? '?' : p.name.characters.first,
                              style: const TextStyle(color: C.navy, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p.name,
                                    style: const TextStyle(
                                        fontSize: 13.5, fontWeight: FontWeight.w700)),
                                Text(
                                  '${p.code}${p.phone.isEmpty ? '' : ' - ${p.phone}'}',
                                  style: kMutedStyle,
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                moneyText(p.balance.abs()),
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: p.balance > 0 ? C.orange : C.green,
                                ),
                              ),
                              Text(
                                p.balance > 0 ? 'مستحق' : 'مسدد',
                                style: const TextStyle(fontSize: 10.5, color: C.muted),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class PartyEditPage extends StatefulWidget {
  final String type;
  final Party? party;
  const PartyEditPage({super.key, required this.type, this.party});

  @override
  State<PartyEditPage> createState() => _PartyEditPageState();
}

class _PartyEditPageState extends State<PartyEditPage> {
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  final _area = TextEditingController();
  final _tax = TextEditingController();
  final _credit = TextEditingController();
  final _opening = TextEditingController();
  final _notes = TextEditingController();

  @override
  void initState() {
    super.initState();
    final p = widget.party;
    if (p != null) {
      _code.text = p.code;
      _name.text = p.name;
      _phone.text = p.phone;
      _email.text = p.email;
      _address.text = p.address;
      _area.text = p.area;
      _tax.text = p.taxNumber;
      _credit.text = (p.creditLimit / 100).toStringAsFixed(2);
      _opening.text = (p.openingBalance / 100).toStringAsFixed(2);
      _notes.text = p.notes;
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.repoOf(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.party == null
            ? (widget.type == 'customer' ? 'عميل جديد' : 'مورد جديد')
            : 'تعديل البيانات'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          AppCard(
            child: Column(
              children: [
                TextField(controller: _name, decoration: const InputDecoration(labelText: 'الاسم *')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _code,
                        decoration: const InputDecoration(
                          labelText: 'الكود',
                          hintText: 'تلقائي إذا تُرك فارغاً',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(labelText: 'الهاتف'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(controller: _address, decoration: const InputDecoration(labelText: 'العنوان')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(controller: _area, decoration: const InputDecoration(labelText: 'المنطقة')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _credit,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'حد الائتمان'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _opening,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'رصيد افتتاحي'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _tax,
                        decoration: const InputDecoration(labelText: 'الرقم الضريبي'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(controller: _notes, decoration: const InputDecoration(labelText: 'ملاحظات')),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () async {
              try {
                await repo.saveParty(Party(
                  id: widget.party?.id,
                  type: widget.type,
                  code: _code.text,
                  name: _name.text,
                  phone: _phone.text,
                  email: _email.text,
                  address: _address.text,
                  area: _area.text,
                  taxNumber: _tax.text,
                  creditLimit: parseMoney(_credit.text),
                  openingBalance: parseMoney(_opening.text),
                  notes: _notes.text,
                ));
                if (!context.mounted) return;
                AppScope.of(context).refresh();
                toast(context, 'تم الحفظ');
                Navigator.pop(context);
              } on ValidationException catch (e) {
                if (context.mounted) toast(context, e.message, error: true);
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }
}

class WarehousesPage extends StatefulWidget {
  const WarehousesPage({super.key});

  @override
  State<WarehousesPage> createState() => _WarehousesPageState();
}

class _WarehousesPageState extends State<WarehousesPage> {
  @override
  Widget build(BuildContext context) {
    final repo = AppScope.repoOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('المخازن')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.gold,
        foregroundColor: C.navy,
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('مخزن جديد'),
      ),
      body: FutureBuilder<List<Warehouse>>(
        future: repo.warehouses(activeOnly: false),
        builder: (context, snap) {
          final list = snap.data ?? const <Warehouse>[];
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final w = list[i];
              return AppCard(
                onTap: () => _edit(context, w),
                child: Row(
                  children: [
                    const Icon(Icons.warehouse_outlined, color: C.navy),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(w.name,
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                          Text('${w.code}${w.address.isEmpty ? '' : ' - ${w.address}'}',
                              style: kMutedStyle),
                        ],
                      ),
                    ),
                    if (!w.isActive)
                      const Text('موقوف', style: TextStyle(fontSize: 11, color: C.red)),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _edit(BuildContext context, Warehouse? w) async {
    final repo = AppScope.repoOf(context);
    final name = TextEditingController(text: w?.name ?? '');
    final code = TextEditingController(text: w?.code ?? '');
    final address = TextEditingController(text: w?.address ?? '');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(w == null ? 'مخزن جديد' : 'تعديل مخزن'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم *')),
            const SizedBox(height: 8),
            TextField(controller: code, decoration: const InputDecoration(labelText: 'الكود')),
            const SizedBox(height: 8),
            TextField(controller: address, decoration: const InputDecoration(labelText: 'العنوان')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () async {
              try {
                await repo.saveWarehouse(Warehouse(
                  id: w?.id,
                  code: code.text.trim().isEmpty
                      ? 'WH${DateTime.now().millisecondsSinceEpoch % 1000}'
                      : code.text.trim(),
                  name: name.text.trim(),
                  address: address.text.trim(),
                  isActive: w?.isActive ?? true,
                ));
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (context.mounted) setState(() {});
              } on Exception catch (e) {
                if (ctx.mounted) toast(ctx, '$e', error: true);
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }
}
