import 'package:flutter/material.dart';

import '../core/export.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/repo.dart';
import '../core/repo_docs.dart';
import '../core/repo_stock.dart';
import '../main.dart';
import 'scanner.dart';
import 'theme.dart';
import 'widgets.dart';

void openDocumentList(BuildContext context, DocType type) {
  pushPage(context, DocumentListPage(type: type));
}

void openDocumentEditor(BuildContext context, DocType type, {int? documentId}) {
  pushPage(context, DocumentEditorPage(type: type, documentId: documentId));
}

class DocumentsHubPage extends StatefulWidget {
  const DocumentsHubPage({super.key});

  @override
  State<DocumentsHubPage> createState() => _DocumentsHubPageState();
}

class _DocumentsHubPageState extends State<DocumentsHubPage> {
  DocType _type = DocType.salesInvoice;

  static const _types = [
    DocType.salesInvoice,
    DocType.purchaseInvoice,
    DocType.quotation,
    DocType.salesReturn,
    DocType.purchaseReturn,
    DocType.transfer,
    DocType.adjustment,
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.gold,
        foregroundColor: C.navy,
        onPressed: () => openDocumentEditor(context, _type),
        icon: const Icon(Icons.add_rounded),
        label: Text(
          '${_type.label} جديدة',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: _types
                  .map(
                    (t) => Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ChoiceChip(
                        label: Text(t.shortLabel),
                        selected: _type == t,
                        onSelected: (_) => setState(() => _type = t),
                        selectedColor: C.navy,
                        labelStyle: TextStyle(
                          fontSize: 12.5,
                          color: _type == t ? Colors.white : C.text,
                        ),
                        showCheckmark: false,
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          Expanded(child: DocumentListBody(type: _type)),
        ],
      ),
    );
  }
}

class DocumentListPage extends StatelessWidget {
  final DocType type;
  const DocumentListPage({super.key, required this.type});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(type.label)),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.gold,
        foregroundColor: C.navy,
        onPressed: () => openDocumentEditor(context, type),
        icon: const Icon(Icons.add_rounded),
        label: const Text('جديد'),
      ),
      body: DocumentListBody(type: type),
    );
  }
}

class DocumentListBody extends StatefulWidget {
  final DocType type;
  const DocumentListBody({super.key, required this.type});

  @override
  State<DocumentListBody> createState() => _DocumentListBodyState();
}

class _DocumentListBodyState extends State<DocumentListBody> {
  final _search = TextEditingController();
  DocStatus? _status;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
          child: SearchField(
            controller: _search,
            hint: 'بحث برقم المستند أو الطرف',
            onChanged: (_) => setState(() {}),
          ),
        ),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final s in [
                null,
                DocStatus.draft,
                DocStatus.posted,
                DocStatus.cancelled,
              ])
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: ChoiceChip(
                    label: Text(s?.label ?? 'الكل'),
                    selected: _status == s,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _status = s),
                    selectedColor: C.goldSoft,
                    labelStyle: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: FutureBuilder<List<DocumentHeader>>(
            future: scope.repo.documents(
              type: widget.type,
              search: _search.text,
              status: _status,
            ),
            builder: (context, snap) {
              final list = snap.data ?? const <DocumentHeader>[];
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (list.isEmpty) {
                return EmptyState(
                  icon: Icons.receipt_long_outlined,
                  message: 'لا توجد ${widget.type.label} بعد',
                  actionLabel: 'إضافة ${widget.type.label}',
                  onAction: () => openDocumentEditor(context, widget.type),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final doc = list[i];
                  return AppCard(
                    onTap: () => openDocumentEditor(
                      context,
                      doc.type,
                      documentId: doc.id,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: C.goldSoft,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Icon(
                            _iconFor(doc.type),
                            size: 19,
                            color: C.navy,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    doc.docNo,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  StatusChip(doc.status),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${doc.partyName.isEmpty ? (doc.type.isTransfer ? '${doc.warehouseName} ← ${doc.toWarehouseName}' : doc.warehouseName) : doc.partyName}'
                                ' - ${fmtDate(doc.docDate)}',
                                style: kMutedStyle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(moneyText(doc.grandTotal), style: kMoneyStyle),
                            if (doc.itemCount > 0)
                              Text(
                                '${doc.itemCount} بند',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: C.muted,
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
    );
  }

  IconData _iconFor(DocType t) => switch (t) {
    DocType.salesInvoice => Icons.point_of_sale_rounded,
    DocType.purchaseInvoice => Icons.shopping_bag_outlined,
    DocType.salesReturn => Icons.assignment_return_outlined,
    DocType.purchaseReturn => Icons.assignment_return_rounded,
    DocType.transfer => Icons.swap_horiz_rounded,
    DocType.adjustment => Icons.tune_rounded,
    DocType.quotation => Icons.request_quote_outlined,
  };
}

class DocumentEditorPage extends StatefulWidget {
  final DocType type;
  final int? documentId;
  const DocumentEditorPage({super.key, required this.type, this.documentId});

  @override
  State<DocumentEditorPage> createState() => _DocumentEditorPageState();
}

class _DocumentEditorPageState extends State<DocumentEditorPage> {
  late DocType _type;
  DocumentHeader? _doc;
  final List<DocumentItem> _items = [];
  DateTime _date = DateTime.now();
  int? _partyId;
  String _partyName = '';
  int? _warehouseId;
  String _warehouseName = '';
  int? _toWarehouseId;
  String _toWarehouseName = '';
  final _notes = TextEditingController();
  final _paid = TextEditingController();
  final _discount = TextEditingController();
  final _additional = TextEditingController();
  final _supplierInvoiceNo = TextEditingController();
  String _paymentMethod = 'cash';
  bool _loading = true;
  bool _saving = false;

  bool _started = false;

  @override
  void initState() {
    super.initState();
    _type = widget.type;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  Future<void> _load() async {
    final repo = AppScope.repoOf(context);
    final whs = await repo.warehouses();
    _warehouseId = whs.isEmpty ? null : whs.first.id;
    _warehouseName = whs.isEmpty ? '' : whs.first.name;
    if (widget.documentId != null) {
      final doc = await repo.document(widget.documentId!);
      if (doc != null) {
        _doc = doc;
        _type = doc.type;
        _date = doc.docDate;
        _partyId = doc.partyId;
        _partyName = doc.partyName;
        _warehouseId = doc.warehouseId;
        _warehouseName = doc.warehouseName;
        _toWarehouseId = doc.toWarehouseId;
        _toWarehouseName = doc.toWarehouseName;
        _notes.text = doc.notes;
        _paymentMethod = doc.paymentMethod;
        _discount.text = (doc.discountTotal / 100).toStringAsFixed(2);
        _additional.text = (doc.additionalCosts / 100).toStringAsFixed(2);
        _items.addAll(await repo.documentItems(doc.id!));
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  bool get _readOnly => _doc != null && _doc!.status != DocStatus.draft;

  int get _docDiscount => parseMoney(_discount.text);
  int get _additionalCosts => parseMoney(_additional.text);
  int get _paidAmount => parseMoney(_paid.text);

  int get _subtotal => RepoDocuments.subtotalOf(_items);
  int get _lineDiscounts => RepoDocuments.discountOf(_items);
  int get _tax => RepoDocuments.taxOf(_items);
  int get _grand =>
      _subtotal - _lineDiscounts - _docDiscount + _tax + _additionalCosts;

  Future<void> _save({required bool post}) async {
    if (_saving) return;
    setState(() => _saving = true);
    final repo = AppScope.repoOf(context);
    try {
      final id = await repo.saveDocument(
        id: widget.documentId,
        type: _type,
        date: _date,
        partyId: _partyId,
        warehouseId: _warehouseId ?? 0,
        toWarehouseId: _toWarehouseId,
        notes: _notes.text,
        paymentMethod: _paymentMethod,
        supplierInvoiceNo: _supplierInvoiceNo.text,
        items: _items,
        additionalCosts: _additionalCosts,
        docDiscount: _docDiscount,
        paidAmount: _type.allowsPayment ? _paidAmount : 0,
        post: post,
      );
      if (!mounted) return;
      AppScope.of(context).refresh();
      toast(context, post ? 'تم ترحيل ${_type.label} بنجاح' : 'تم حفظ المسودة');
      if (widget.documentId == null) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => DocumentEditorPage(type: _type, documentId: id),
          ),
        );
      } else {
        setState(() => _saving = false);
        await _load();
      }
    } on ValidationException catch (e) {
      if (mounted) toast(context, e.message, error: true);
      setState(() => _saving = false);
    } catch (e) {
      if (mounted) toast(context, 'خطأ: $e', error: true);
      setState(() => _saving = false);
    }
  }

  /// Reads a barcode with the camera and opens the item sheet for that product.
  Future<void> _scanItem() async {
    final code = await scanBarcode(context);
    if (code == null || !mounted) return;
    await _openScannedProduct(code);
  }

  Future<void> _openScannedProduct(String code) async {
    final repo = AppScope.repoOf(context);
    final product = await repo.productByBarcode(code);
    if (!mounted) return;
    if (product == null) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('باركود غير مسجل'),
          content: Text(
            'الباركود $code غير مربوط بأي صنف.\n'
            'أضفه في شاشة الأصناف أول مرة، وبعد كده القراءة هتلاقيه على طول.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('تمام'),
            ),
          ],
        ),
      );
      return;
    }
    final item = await showModalBottomSheet<DocumentItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.bg,
      builder: (_) => _ItemSheet(
        type: _type,
        warehouseId: _warehouseId,
        initialProduct: product,
      ),
    );
    if (item != null && mounted) setState(() => _items.add(item));
  }

  Future<void> _addItem() async {
    final item = await showModalBottomSheet<DocumentItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.bg,
      builder: (_) => _ItemSheet(type: _type, warehouseId: _warehouseId),
    );
    if (item != null) setState(() => _items.add(item));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _doc == null
              ? '${_type.label} جديدة'
              : '${_type.label} ${_doc!.docNo}',
        ),
        actions: [
          if (!_readOnly)
            IconButton(
              tooltip: 'قراءة باركود بالكاميرا',
              icon: const Icon(Icons.qr_code_scanner_rounded),
              onPressed: _scanItem,
            ),
          if (_doc != null)
            IconButton(
              tooltip: 'مشاركة PDF',
              icon: const Icon(Icons.picture_as_pdf_outlined),
              onPressed: () => shareDocumentPdf(context, _doc!.id!),
            ),
          if (_doc != null && _doc!.status == DocStatus.posted)
            IconButton(
              tooltip: 'إلغاء المستند',
              icon: const Icon(Icons.cancel_outlined),
              onPressed: _cancelDocument,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 120),
              children: [
                AppCard(
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: PickerTile(
                              label: 'التاريخ',
                              icon: Icons.event_rounded,
                              value: fmtDate(_date),
                              onTap: _readOnly
                                  ? null
                                  : () async {
                                      final d = await pickDate(context, _date);
                                      if (d != null) setState(() => _date = d);
                                    },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_type.partyType != null)
                        PickerTile(
                          label: _type.partyType == 'customer'
                              ? 'العميل'
                              : 'المورد',
                          value: _partyName.isEmpty ? 'اختر' : _partyName,
                          onTap: _readOnly ? null : _pickParty,
                        ),
                      const SizedBox(height: 8),
                      PickerTile(
                        label: _type.isTransfer ? 'من مخزن' : 'المخزن',
                        value: _warehouseName.isEmpty ? 'اختر' : _warehouseName,
                        onTap: _readOnly ? null : () => _pickWarehouse(false),
                      ),
                      if (_type.isTransfer) ...[
                        const SizedBox(height: 8),
                        PickerTile(
                          label: 'إلى مخزن',
                          value: _toWarehouseName.isEmpty
                              ? 'اختر'
                              : _toWarehouseName,
                          onTap: _readOnly ? null : () => _pickWarehouse(true),
                        ),
                      ],
                      if (_type.allowsPayment) ...[
                        const SizedBox(height: 8),
                        PickerTile(
                          label: 'طريقة الدفع',
                          value: switch (_paymentMethod) {
                            'credit' => 'آجل',
                            'bank' => 'تحويل بنكي',
                            _ => 'نقدي',
                          },
                          onTap: _readOnly ? null : _pickPaymentMethod,
                        ),
                      ],
                      if (_type == DocType.purchaseInvoice) ...[
                        const SizedBox(height: 8),
                        TextField(
                          controller: _supplierInvoiceNo,
                          enabled: !_readOnly,
                          decoration: const InputDecoration(
                            labelText: 'رقم فاتورة المورد (اختياري)',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('البنود (${_items.length})', style: kTitleStyle),
                    const Spacer(),
                    if (!_readOnly)
                      TextButton.icon(
                        onPressed: _addItem,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('إضافة بند'),
                      ),
                  ],
                ),
                if (_items.isEmpty)
                  AppCard(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Center(
                        child: Text(
                          _type.isAdjustment
                              ? 'أضف الأصناف التى تم جردها بالكمية الفعلية'
                              : 'لم تُضف بنود بعد',
                          style: kMutedStyle,
                        ),
                      ),
                    ),
                  )
                else
                  ..._items.asMap().entries.map(
                    (e) => _itemCard(e.key, e.value),
                  ),
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    children: [
                      MoneyRow('الإجمالي قبل الخصم', moneyText(_subtotal)),
                      MoneyRow('خصم البنود', moneyText(_lineDiscounts)),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 100,
                              child: Text(
                                'خصم الفاتورة',
                                style: TextStyle(fontSize: 13, color: C.muted),
                              ),
                            ),
                            Expanded(
                              child: TextField(
                                controller: _discount,
                                enabled: !_readOnly,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  isDense: true,
                                  hintText: '0.00',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_type == DocType.purchaseInvoice)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              const SizedBox(
                                width: 100,
                                child: Text(
                                  'مصروفات إضافية',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: C.muted,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: TextField(
                                  controller: _additional,
                                  enabled: !_readOnly,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  onChanged: (_) => setState(() {}),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    hintText: '0.00',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      MoneyRow('الضريبة', moneyText(_tax)),
                      const Divider(height: 16),
                      MoneyRow(
                        'الإجمالي',
                        moneyText(_grand),
                        bold: true,
                        color: C.navy,
                      ),
                      if (_type.allowsPayment && !_readOnly)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              const SizedBox(
                                width: 100,
                                child: Text(
                                  'المدفوع',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: C.muted,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: TextField(
                                  controller: _paid,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  onChanged: (_) => setState(() {}),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    hintText: '0.00',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (_doc != null && _doc!.status == DocStatus.posted)
                        MoneyRow(
                          'المتبقي',
                          moneyText(_doc!.remaining),
                          bold: true,
                          color: C.orange,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AppCard(
                  child: TextField(
                    controller: _notes,
                    enabled: !_readOnly,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'ملاحظات'),
                  ),
                ),
                if (_readOnly)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: AppCard(
                      color: C.goldSoft,
                      child: Text(
                        _doc!.status == DocStatus.cancelled
                            ? 'هذا المستند ملغي ولا يمكن تعديله.'
                            : 'هذا المستند مرحّل ولا يمكن تعديله. استخدم الإلغاء لعكس حركته.',
                        style: const TextStyle(fontSize: 12.5, color: C.navy),
                      ),
                    ),
                  ),
              ],
            ),
      bottomNavigationBar: _loading || _readOnly
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: const BoxDecoration(
                  color: C.white,
                  border: Border(top: BorderSide(color: C.line)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saving ? null : () => _save(post: false),
                        child: const Text('حفظ كمسودة'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: _saving ? null : () => _save(post: true),
                        icon: const Icon(
                          Icons.check_circle_outline_rounded,
                          size: 18,
                        ),
                        label: Text(
                          _type.isAdjustment || _type.isTransfer
                              ? 'ترحيل'
                              : 'ترحيل الفاتورة',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _itemCard(int index, DocumentItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.productName,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${fmtQty(item.qty)} ${item.unitName} × ${fmtMoney(item.unitPrice)}'
                        '${item.lotNumber.isEmpty ? '' : ' - تشغيلة ${item.lotNumber}'}',
                        style: kMutedStyle,
                      ),
                    ],
                  ),
                ),
                Text(moneyText(item.lineTotal), style: kMoneyStyle),
                if (!_readOnly)
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: C.red,
                    ),
                    onPressed: () => setState(() => _items.removeAt(index)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickParty() async {
    final repo = AppScope.repoOf(context);
    final list = await repo.parties(_type.partyType!, activeOnly: true);
    if (!mounted) return;
    final picked = await _showPicker<Party>(
      context,
      title: _type.partyType == 'customer' ? 'اختر العميل' : 'اختر المورد',
      items: list,
      label: (p) => p.name,
      subtitle: (p) => '${p.code} - رصيد ${moneyText(p.balance)}',
      onAdd: () async {
        pushPage(context, _QuickPartyPage(type: _type.partyType!));
      },
    );
    if (picked != null) {
      setState(() {
        _partyId = picked.id;
        _partyName = picked.name;
      });
    }
  }

  Future<void> _pickWarehouse(bool destination) async {
    final repo = AppScope.repoOf(context);
    final list = await repo.warehouses();
    if (!mounted) return;
    final picked = await _showPicker<Warehouse>(
      context,
      title: destination ? 'مخزن الوجهة' : 'المخزن',
      items: list,
      label: (w) => w.name,
      subtitle: (w) => w.code,
    );
    if (picked != null) {
      setState(() {
        if (destination) {
          _toWarehouseId = picked.id;
          _toWarehouseName = picked.name;
        } else {
          _warehouseId = picked.id;
          _warehouseName = picked.name;
        }
      });
    }
  }

  Future<void> _pickPaymentMethod() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('طريقة الدفع', style: kTitleStyle),
            ),
            for (final e in const {
              'cash': 'نقدي',
              'credit': 'آجل',
              'bank': 'تحويل بنكي',
            }.entries)
              ListTile(
                title: Text(e.value),
                onTap: () => Navigator.pop(c, e.key),
              ),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => _paymentMethod = picked);
  }

  Future<void> _cancelDocument() async {
    final repo = AppScope.repoOf(context);
    final ok = await confirmDialog(
      context,
      title: 'إلغاء المستند',
      message: 'سيتم عكس حركة المخزون المرتبطة بهذا المستند. هل تريد المتابعة؟',
      okLabel: 'إلغاء المستند',
      danger: true,
    );
    if (!ok) return;
    try {
      await repo.cancelDocument(_doc!.id!);
      if (!mounted) return;
      AppScope.of(context).refresh();
      toast(context, 'تم إلغاء المستند');
      await _load();
    } on ValidationException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }
}

Future<T?> _showPicker<T>(
  BuildContext context, {
  required String title,
  required List<T> items,
  required String Function(T) label,
  String Function(T)? subtitle,
  Future<void> Function()? onAdd,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    builder: (c) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      builder: (c, controller) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Text(title, style: kTitleStyle),
                const Spacer(),
                if (onAdd != null)
                  TextButton.icon(
                    onPressed: () async {
                      await onAdd();
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('جديد'),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: items.isEmpty
                ? const EmptyState(message: 'لا توجد بيانات')
                : ListView.separated(
                    controller: controller,
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (c, i) => ListTile(
                      title: Text(
                        label(items[i]),
                        style: const TextStyle(fontSize: 14),
                      ),
                      subtitle: subtitle == null
                          ? null
                          : Text(
                              subtitle(items[i]),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: C.muted,
                              ),
                            ),
                      onTap: () => Navigator.pop(c, items[i]),
                    ),
                  ),
          ),
        ],
      ),
    ),
  );
}

class _ItemSheet extends StatefulWidget {
  final DocType type;
  final int? warehouseId;
  final Product? initialProduct;
  const _ItemSheet({required this.type, this.warehouseId, this.initialProduct});

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  final _search = TextEditingController();
  Product? _product;
  List<ProductUnit> _units = const [];
  ProductUnit? _unit;
  final _qty = TextEditingController(text: '1');
  final _price = TextEditingController();
  final _discount = TextEditingController();
  final _tax = TextEditingController();
  final _lot = TextEditingController();
  List<Lot> _lots = const [];
  int? _lotId;

  @override
  void initState() {
    super.initState();
    final p = widget.initialProduct;
    if (p != null) {
      _product = p;
      _price.text =
          ((widget.type.isStockIn ? p.purchasePrice : p.retailPrice) / 100)
              .toStringAsFixed(2);
      _tax.text = p.defaultTaxRate.toStringAsFixed(0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _applyProduct(p, refetchUnits: true);
      });
    }
  }

  Future<void> _applyProduct(Product p, {bool refetchUnits = false}) async {
    final repo = AppScope.repoOf(context);
    final units = refetchUnits || _units.isEmpty
        ? await repo.productUnits(p.id!)
        : _units;
    final lots = p.trackExpiry ? await repo.lots(productId: p.id!) : <Lot>[];
    if (!mounted) return;
    setState(() {
      _product = p;
      _units = units;
      _unit = units.isEmpty ? null : units.first;
      _price.text =
          ((widget.type.isStockIn ? p.purchasePrice : p.retailPrice) / 100)
              .toStringAsFixed(2);
      _tax.text = p.defaultTaxRate.toStringAsFixed(0);
      _lots = lots;
      _lotId = lots.isEmpty ? null : lots.first.id;
      if (lots.isNotEmpty) _lot.text = lots.first.lotNumber;
    });
  }

  Future<void> _scanIntoSheet() async {
    final code = await scanBarcode(context);
    if (code == null || !mounted) return;
    final repo = AppScope.repoOf(context);
    final p = await repo.productByBarcode(code);
    if (!mounted) return;
    if (p == null) {
      toast(context, 'الباركود $code غير مسجل في الأصناف', error: true);
      return;
    }
    await _applyProduct(p);
  }

  Future<void> _pickProduct() async {
    final repo = AppScope.repoOf(context);
    final list = await repo.products(search: _search.text, activeOnly: true);
    if (!mounted) return;
    final p = await _showPicker<Product>(
      context,
      title: 'اختر الصنف',
      items: list,
      label: (e) => e.name,
      subtitle: (e) => '${e.code} - متاح ${fmtQty(e.onHand)}',
    );
    if (p == null) return;
    final units = await repo.productUnits(p.id!);
    final lots = p.trackExpiry ? await repo.lots(productId: p.id!) : <Lot>[];
    setState(() {
      _product = p;
      _units = units;
      _unit = units.isEmpty ? null : units.first;
      _price.text =
          ((widget.type.isStockIn ? p.purchasePrice : p.retailPrice) / 100)
              .toStringAsFixed(2);
      _tax.text = p.defaultTaxRate.toStringAsFixed(0);
      _lots = lots;
      _lotId = lots.isEmpty ? null : lots.first.id;
      if (lots.isNotEmpty) _lot.text = lots.first.lotNumber;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 12, 12, bottom + 12),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.type.isAdjustment ? 'بند جرد' : 'بند جديد',
              style: kTitleStyle,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: SearchField(
                    controller: _search,
                    hint: 'ابحث بالاسم أو الكود أو الباركود',
                    onChanged: (_) async {
                      final repo = AppScope.repoOf(context);
                      final code = _search.text.trim();
                      if (code.length >= 4) {
                        final p = await repo.productByBarcode(code);
                        if (p != null) {
                          final units = await repo.productUnits(p.id!);
                          setState(() {
                            _product = p;
                            _units = units;
                            _unit = units.isEmpty ? null : units.first;
                            _price.text =
                                ((widget.type.isStockIn
                                            ? p.purchasePrice
                                            : p.retailPrice) /
                                        100)
                                    .toStringAsFixed(2);
                            _tax.text = p.defaultTaxRate.toStringAsFixed(0);
                          });
                        }
                      }
                      setState(() {});
                    },
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  tooltip: 'قراءة باركود بالكاميرا',
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  onPressed: _scanIntoSheet,
                ),
              ],
            ),
            const SizedBox(height: 8),
            PickerTile(
              label: 'الصنف',
              value: _product?.name ?? 'اختر الصنف',
              onTap: _pickProduct,
            ),
            if (_product != null) ...[
              const SizedBox(height: 8),
              PickerTile(
                label: 'الوحدة',
                value: _unit == null
                    ? 'قطعة'
                    : '${_unit!.unitName} (×${fmtQty(_unit!.factorToBase)})',
                onTap: () async {
                  final u = await _showPicker<ProductUnit>(
                    context,
                    title: 'الوحدة',
                    items: _units,
                    label: (e) => e.unitName,
                    subtitle: (e) => 'معامل ${fmtQty(e.factorToBase)}',
                  );
                  if (u != null) setState(() => _unit = u);
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: QtyField(
                      controller: _qty,
                      label: widget.type.isAdjustment
                          ? 'الكمية الفعلية'
                          : 'الكمية',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AmountField(controller: _price, label: 'السعر'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: AmountField(
                      controller: _discount,
                      label: 'خصم البند',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AmountField(controller: _tax, label: 'ضريبة %'),
                  ),
                ],
              ),
              if (_product!.trackExpiry) ...[
                const SizedBox(height: 8),
                PickerTile(
                  label: 'التشغيلة',
                  value: _lotId == null ? 'بدون' : _lot.text,
                  onTap: () async {
                    final l = await _showPicker<Lot>(
                      context,
                      title: 'التشغيلة',
                      items: _lots,
                      label: (e) => e.lotNumber,
                      subtitle: (e) => e.expiryDate == null
                          ? ''
                          : 'تنتهي ${fmtDate(e.expiryDate!)}',
                    );
                    if (l != null) {
                      setState(() {
                        _lotId = l.id;
                        _lot.text = l.lotNumber;
                      });
                    }
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _lot,
                  decoration: const InputDecoration(
                    labelText: 'أو اكتب رقم تشغيلة جديدة',
                    hintText: 'يُستخدم لو التشغيلة غير مسجلة',
                  ),
                ),
              ],
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _product == null
                  ? null
                  : () async {
                      final qty = parseQty(_qty.text);
                      if (qty <= 0) {
                        toast(
                          context,
                          'الكمية يجب أن تكون أكبر من صفر',
                          error: true,
                        );
                        return;
                      }
                      var lotId = _lotId;
                      if (_product!.trackExpiry &&
                          _lot.text.trim().isNotEmpty) {
                        final repo = AppScope.repoOf(context);
                        lotId = await repo.createLot(
                          Lot(
                            productId: _product!.id!,
                            lotNumber: _lot.text.trim(),
                          ),
                        );
                      }
                      final item = DocumentItem(
                        productId: _product!.id!,
                        productName: _product!.name,
                        productCode: _product!.code,
                        unitId: _unit?.unitId ?? _product!.baseUnitId ?? 1,
                        unitName: _unit?.unitName ?? _product!.baseUnitName,
                        factorToBase: _unit?.factorToBase ?? 1,
                        qty: qty,
                        unitPrice: parseMoney(_price.text),
                        discountAmount: parseMoney(_discount.text),
                        taxRate: parseQty(_tax.text),
                        lotId: lotId,
                        lotNumber: _lot.text.trim(),
                      )..recalc();
                      if (!context.mounted) return;
                      Navigator.pop(context, item);
                    },
              child: const Text('إضافة البند'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Minimal party creation used from inside the invoice editor.
class _QuickPartyPage extends StatefulWidget {
  final String type;
  const _QuickPartyPage({required this.type});

  @override
  State<_QuickPartyPage> createState() => _QuickPartyPageState();
}

class _QuickPartyPageState extends State<_QuickPartyPage> {
  final _name = TextEditingController();
  final _phone = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.type == 'customer' ? 'عميل جديد' : 'مورد جديد'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'الاسم *'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phone,
              decoration: const InputDecoration(labelText: 'الهاتف'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                final repo = AppScope.repoOf(context);
                try {
                  await repo.saveParty(
                    Party(
                      type: widget.type,
                      name: _name.text,
                      phone: _phone.text,
                    ),
                  );
                  if (!context.mounted) return;
                  Navigator.pop(context);
                } on ValidationException catch (e) {
                  if (context.mounted) toast(context, e.message, error: true);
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
