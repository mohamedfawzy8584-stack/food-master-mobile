import 'format.dart';

/// Domain models for FOOD MASTER MOBILE.
///
/// Money is always integer piasters. Quantities are doubles in the product's
/// base unit unless stated otherwise.

enum DocType {
  salesInvoice,
  purchaseInvoice,
  salesReturn,
  purchaseReturn,
  transfer,
  adjustment,
  quotation,
}

extension DocTypeX on DocType {
  String get code => switch (this) {
    DocType.salesInvoice => 'SI',
    DocType.purchaseInvoice => 'PI',
    DocType.salesReturn => 'SR',
    DocType.purchaseReturn => 'PR',
    DocType.transfer => 'TR',
    DocType.adjustment => 'AD',
    DocType.quotation => 'QT',
  };

  String get label => switch (this) {
    DocType.salesInvoice => 'فاتورة بيع',
    DocType.purchaseInvoice => 'فاتورة شراء',
    DocType.salesReturn => 'مرتجع بيع',
    DocType.purchaseReturn => 'مرتجع شراء',
    DocType.transfer => 'تحويل مخزني',
    DocType.adjustment => 'تسوية جرد',
    DocType.quotation => 'عرض سعر',
  };

  String get shortLabel => switch (this) {
    DocType.salesInvoice => 'بيع',
    DocType.purchaseInvoice => 'شراء',
    DocType.salesReturn => 'مرتجع بيع',
    DocType.purchaseReturn => 'مرتجع شراء',
    DocType.transfer => 'تحويل',
    DocType.adjustment => 'تسوية',
    DocType.quotation => 'عرض سعر',
  };

  /// Party this document needs.
  String? get partyType => switch (this) {
    DocType.salesInvoice || DocType.salesReturn || DocType.quotation => 'customer',
    DocType.purchaseInvoice || DocType.purchaseReturn => 'supplier',
    _ => null,
  };

  bool get isStockOut => this == DocType.salesInvoice || this == DocType.purchaseReturn;

  bool get isStockIn => this == DocType.purchaseInvoice || this == DocType.salesReturn;

  bool get isTransfer => this == DocType.transfer;

  bool get isAdjustment => this == DocType.adjustment;

  bool get affectsStock => this != DocType.quotation;

  bool get affectsParty => this != DocType.transfer && this != DocType.adjustment;

  bool get allowsPayment => this == DocType.salesInvoice || this == DocType.purchaseInvoice;

  static DocType fromCode(String c) => DocType.values.firstWhere(
    (t) => t.code == c,
    orElse: () => DocType.salesInvoice,
  );
}

enum DocStatus { draft, posted, cancelled }

extension DocStatusX on DocStatus {
  String get code => switch (this) {
    DocStatus.draft => 'draft',
    DocStatus.posted => 'posted',
    DocStatus.cancelled => 'cancelled',
  };

  String get label => switch (this) {
    DocStatus.draft => 'مسودة',
    DocStatus.posted => 'مرحّل',
    DocStatus.cancelled => 'ملغي',
  };

  static DocStatus fromCode(String c) => DocStatus.values.firstWhere(
    (s) => s.code == c,
    orElse: () => DocStatus.draft,
  );
}

class AppSettings {
  int id;
  String companyName;
  String address;
  String phone;
  String taxNumber;
  String currency;
  bool taxEnabled;
  double defaultTaxRate;
  bool allowNegativeStock;
  int expiryAlertDays;
  String costingMethod;

  AppSettings({
    this.id = 1,
    this.companyName = 'شركة فود ماستر للتجارة والتوزيع',
    this.address = 'القاهرة - مصر',
    this.phone = '',
    this.taxNumber = '',
    this.currency = 'EGP',
    this.taxEnabled = false,
    this.defaultTaxRate = 0,
    this.allowNegativeStock = false,
    this.expiryAlertDays = 30,
    this.costingMethod = 'MAVG',
  });

  factory AppSettings.fromMap(Map<String, Object?> m) => AppSettings(
    id: (m['id'] as int?) ?? 1,
    companyName: (m['company_name'] as String?) ?? '',
    address: (m['address'] as String?) ?? '',
    phone: (m['phone'] as String?) ?? '',
    taxNumber: (m['tax_number'] as String?) ?? '',
    currency: (m['currency'] as String?) ?? 'EGP',
    taxEnabled: ((m['tax_enabled'] as int?) ?? 0) == 1,
    defaultTaxRate: ((m['default_tax_rate'] as num?) ?? 0).toDouble(),
    allowNegativeStock: ((m['allow_negative_stock'] as int?) ?? 0) == 1,
    expiryAlertDays: (m['expiry_alert_days'] as int?) ?? 30,
    costingMethod: (m['costing_method'] as String?) ?? 'MAVG',
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'company_name': companyName,
    'address': address,
    'phone': phone,
    'tax_number': taxNumber,
    'currency': currency,
    'tax_enabled': taxEnabled ? 1 : 0,
    'default_tax_rate': defaultTaxRate,
    'allow_negative_stock': allowNegativeStock ? 1 : 0,
    'expiry_alert_days': expiryAlertDays,
    'costing_method': costingMethod,
  };
}

class Warehouse {
  int? id;
  String code;
  String name;
  String address;
  String manager;
  bool isActive;
  Warehouse({
    this.id,
    required this.code,
    required this.name,
    this.address = '',
    this.manager = '',
    this.isActive = true,
  });

  factory Warehouse.fromMap(Map<String, Object?> m) => Warehouse(
    id: m['id'] as int?,
    code: (m['code'] as String?) ?? '',
    name: (m['name'] as String?) ?? '',
    address: (m['address'] as String?) ?? '',
    manager: (m['manager'] as String?) ?? '',
    isActive: ((m['is_active'] as int?) ?? 1) == 1,
  );

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'code': code,
    'name': name,
    'address': address,
    'manager': manager,
    'is_active': isActive ? 1 : 0,
  };
}

class Category {
  int? id;
  String name;
  Category({this.id, required this.name});
  factory Category.fromMap(Map<String, Object?> m) =>
      Category(id: m['id'] as int?, name: (m['name'] as String?) ?? '');
  Map<String, Object?> toMap() => {if (id != null) 'id': id, 'name': name};
}

class Unit {
  int? id;
  String name;
  String symbol;
  Unit({this.id, required this.name, this.symbol = ''});
  factory Unit.fromMap(Map<String, Object?> m) => Unit(
    id: m['id'] as int?,
    name: (m['name'] as String?) ?? '',
    symbol: (m['symbol'] as String?) ?? '',
  );
  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'name': name,
    'symbol': symbol,
  };
}

class Product {
  int? id;
  String code;
  String? barcode;
  String name;
  String altName;
  int? categoryId;
  String categoryName;
  String brand;
  int? baseUnitId;
  String baseUnitName;
  int purchasePrice;
  int retailPrice;
  int wholesalePrice;
  double minQty;
  double reorderQty;
  double defaultTaxRate;
  bool trackExpiry;
  int avgCost;
  bool isActive;
  double onHand;

  Product({
    this.id,
    this.code = '',
    this.barcode,
    this.name = '',
    this.altName = '',
    this.categoryId,
    this.categoryName = '',
    this.brand = '',
    this.baseUnitId,
    this.baseUnitName = '',
    this.purchasePrice = 0,
    this.retailPrice = 0,
    this.wholesalePrice = 0,
    this.minQty = 0,
    this.reorderQty = 0,
    this.defaultTaxRate = 0,
    this.trackExpiry = false,
    this.avgCost = 0,
    this.isActive = true,
    this.onHand = 0,
  });

  factory Product.fromMap(Map<String, Object?> m) => Product(
    id: m['id'] as int?,
    code: (m['code'] as String?) ?? '',
    barcode: m['barcode'] as String?,
    name: (m['name'] as String?) ?? '',
    altName: (m['alt_name'] as String?) ?? '',
    categoryId: m['category_id'] as int?,
    categoryName: (m['category_name'] as String?) ?? '',
    brand: (m['brand'] as String?) ?? '',
    baseUnitId: m['base_unit_id'] as int?,
    baseUnitName: (m['base_unit_name'] as String?) ?? '',
    purchasePrice: ((m['purchase_price'] as num?) ?? 0).round(),
    retailPrice: ((m['retail_price'] as num?) ?? 0).round(),
    wholesalePrice: ((m['wholesale_price'] as num?) ?? 0).round(),
    minQty: ((m['min_qty'] as num?) ?? 0).toDouble(),
    reorderQty: ((m['reorder_qty'] as num?) ?? 0).toDouble(),
    defaultTaxRate: ((m['default_tax_rate'] as num?) ?? 0).toDouble(),
    trackExpiry: ((m['track_expiry'] as int?) ?? 0) == 1,
    avgCost: ((m['avg_cost'] as num?) ?? 0).round(),
    isActive: ((m['is_active'] as int?) ?? 1) == 1,
    onHand: ((m['on_hand'] as num?) ?? 0).toDouble(),
  );

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'code': code,
    'barcode': barcode,
    'name': name,
    'alt_name': altName,
    'category_id': categoryId,
    'brand': brand,
    'base_unit_id': baseUnitId,
    'purchase_price': purchasePrice,
    'retail_price': retailPrice,
    'wholesale_price': wholesalePrice,
    'min_qty': minQty,
    'reorder_qty': reorderQty,
    'default_tax_rate': defaultTaxRate,
    'track_expiry': trackExpiry ? 1 : 0,
    'avg_cost': avgCost,
    'is_active': isActive ? 1 : 0,
  };
}

class ProductUnit {
  int? id;
  int productId;
  int unitId;
  String unitName;
  double factorToBase;
  String? barcode;
  int salePrice;
  int purchasePrice;

  ProductUnit({
    this.id,
    required this.productId,
    required this.unitId,
    this.unitName = '',
    this.factorToBase = 1,
    this.barcode,
    this.salePrice = 0,
    this.purchasePrice = 0,
  });

  factory ProductUnit.fromMap(Map<String, Object?> m) => ProductUnit(
    id: m['id'] as int?,
    productId: (m['product_id'] as int?) ?? 0,
    unitId: (m['unit_id'] as int?) ?? 0,
    unitName: (m['unit_name'] as String?) ?? '',
    factorToBase: ((m['factor_to_base'] as num?) ?? 1).toDouble(),
    barcode: m['barcode'] as String?,
    salePrice: ((m['sale_price'] as num?) ?? 0).round(),
    purchasePrice: ((m['purchase_price'] as num?) ?? 0).round(),
  );

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'product_id': productId,
    'unit_id': unitId,
    'factor_to_base': factorToBase,
    'barcode': barcode,
    'sale_price': salePrice,
    'purchase_price': purchasePrice,
  };
}

class Party {
  int? id;
  String type; // customer | supplier
  String code;
  String name;
  String phone;
  String email;
  String address;
  String area;
  String taxNumber;
  int creditLimit;
  int paymentTermsDays;
  int openingBalance;
  String notes;
  bool isActive;
  int balance;

  Party({
    this.id,
    this.type = 'customer',
    this.code = '',
    this.name = '',
    this.phone = '',
    this.email = '',
    this.address = '',
    this.area = '',
    this.taxNumber = '',
    this.creditLimit = 0,
    this.paymentTermsDays = 0,
    this.openingBalance = 0,
    this.notes = '',
    this.isActive = true,
    this.balance = 0,
  });

  factory Party.fromMap(Map<String, Object?> m) => Party(
    id: m['id'] as int?,
    type: (m['party_type'] as String?) ?? 'customer',
    code: (m['code'] as String?) ?? '',
    name: (m['name'] as String?) ?? '',
    phone: (m['phone'] as String?) ?? '',
    email: (m['email'] as String?) ?? '',
    address: (m['address'] as String?) ?? '',
    area: (m['area'] as String?) ?? '',
    taxNumber: (m['tax_number'] as String?) ?? '',
    creditLimit: ((m['credit_limit'] as num?) ?? 0).round(),
    paymentTermsDays: (m['payment_terms_days'] as int?) ?? 0,
    openingBalance: ((m['opening_balance'] as num?) ?? 0).round(),
    notes: (m['notes'] as String?) ?? '',
    isActive: ((m['is_active'] as int?) ?? 1) == 1,
    balance: ((m['balance'] as num?) ?? 0).round(),
  );

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'party_type': type,
    'code': code,
    'name': name,
    'phone': phone,
    'email': email,
    'address': address,
    'area': area,
    'tax_number': taxNumber,
    'credit_limit': creditLimit,
    'payment_terms_days': paymentTermsDays,
    'opening_balance': openingBalance,
    'notes': notes,
    'is_active': isActive ? 1 : 0,
  };
}

class Lot {
  int? id;
  int productId;
  String lotNumber;
  DateTime? productionDate;
  DateTime? expiryDate;
  int? supplierId;
  double qty;

  Lot({
    this.id,
    required this.productId,
    required this.lotNumber,
    this.productionDate,
    this.expiryDate,
    this.supplierId,
    this.qty = 0,
  });

  factory Lot.fromMap(Map<String, Object?> m) => Lot(
    id: m['id'] as int?,
    productId: (m['product_id'] as int?) ?? 0,
    lotNumber: (m['lot_number'] as String?) ?? '',
    productionDate: m['production_date'] == null
        ? null
        : DateTime.tryParse(m['production_date'] as String),
    expiryDate: m['expiry_date'] == null
        ? null
        : DateTime.tryParse(m['expiry_date'] as String),
    supplierId: m['supplier_id'] as int?,
    qty: ((m['qty'] as num?) ?? 0).toDouble(),
  );

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'product_id': productId,
    'lot_number': lotNumber,
    'production_date': productionDate == null ? null : fmtDbDate(productionDate!),
    'expiry_date': expiryDate == null ? null : fmtDbDate(expiryDate!),
    'supplier_id': supplierId,
  };
}

String fmtDbDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class DocumentHeader {
  int? id;
  DocType type;
  String docNo;
  DateTime docDate;
  String? partyType;
  int? partyId;
  String partyName;
  int? warehouseId;
  String warehouseName;
  int? toWarehouseId;
  String toWarehouseName;
  DocStatus status;
  int subtotal;
  int discountTotal;
  int taxTotal;
  int additionalCosts;
  int grandTotal;
  int paidTotal;
  String notes;
  String paymentMethod;
  int itemCount;

  DocumentHeader({
    this.id,
    this.type = DocType.salesInvoice,
    this.docNo = '',
    DateTime? docDate,
    this.partyType,
    this.partyId,
    this.partyName = '',
    this.warehouseId,
    this.warehouseName = '',
    this.toWarehouseId,
    this.toWarehouseName = '',
    this.status = DocStatus.draft,
    this.subtotal = 0,
    this.discountTotal = 0,
    this.taxTotal = 0,
    this.additionalCosts = 0,
    this.grandTotal = 0,
    this.paidTotal = 0,
    this.notes = '',
    this.paymentMethod = 'cash',
    this.itemCount = 0,
  }) : docDate = docDate ?? DateTime.now();

  int get remaining => grandTotal - paidTotal;

  factory DocumentHeader.fromMap(Map<String, Object?> m) => DocumentHeader(
    id: m['id'] as int?,
    type: DocTypeX.fromCode((m['doc_type'] as String?) ?? 'SI'),
    docNo: (m['doc_no'] as String?) ?? '',
    docDate: parseDbDate(m['doc_date'] as String?),
    partyType: m['party_type'] as String?,
    partyId: m['party_id'] as int?,
    partyName: (m['party_name'] as String?) ?? '',
    warehouseId: m['warehouse_id'] as int?,
    warehouseName: (m['warehouse_name'] as String?) ?? '',
    toWarehouseId: m['to_warehouse_id'] as int?,
    toWarehouseName: (m['to_warehouse_name'] as String?) ?? '',
    status: DocStatusX.fromCode((m['status'] as String?) ?? 'draft'),
    subtotal: ((m['subtotal'] as num?) ?? 0).round(),
    discountTotal: ((m['discount_total'] as num?) ?? 0).round(),
    taxTotal: ((m['tax_total'] as num?) ?? 0).round(),
    additionalCosts: ((m['additional_costs'] as num?) ?? 0).round(),
    grandTotal: ((m['grand_total'] as num?) ?? 0).round(),
    paidTotal: ((m['paid_total'] as num?) ?? 0).round(),
    notes: (m['notes'] as String?) ?? '',
    paymentMethod: (m['payment_method'] as String?) ?? 'cash',
    itemCount: (m['item_count'] as int?) ?? 0,
  );

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'doc_type': type.code,
    'doc_no': docNo,
    'doc_date': fmtDbDate(docDate),
    'party_type': partyType,
    'party_id': partyId,
    'warehouse_id': warehouseId,
    'to_warehouse_id': toWarehouseId,
    'status': status.code,
    'subtotal': subtotal,
    'discount_total': discountTotal,
    'tax_total': taxTotal,
    'additional_costs': additionalCosts,
    'grand_total': grandTotal,
    'paid_total': paidTotal,
    'notes': notes,
    'payment_method': paymentMethod,
  };
}

class DocumentItem {
  int? id;
  int? documentId;
  int productId;
  String productName;
  String productCode;
  int unitId;
  String unitName;
  int? lotId;
  String lotNumber;
  double qty;
  double factorToBase;
  double qtyBase;
  int unitPrice;
  int discountAmount;
  double taxRate;
  int taxAmount;
  int lineTotal;
  int unitCostAtPosting;
  bool trackExpiry;
  double stockOnHand;

  DocumentItem({
    this.id,
    this.documentId,
    this.productId = 0,
    this.productName = '',
    this.productCode = '',
    this.unitId = 0,
    this.unitName = '',
    this.lotId,
    this.lotNumber = '',
    this.qty = 1,
    this.factorToBase = 1,
    this.qtyBase = 0,
    this.unitPrice = 0,
    this.discountAmount = 0,
    this.taxRate = 0,
    this.taxAmount = 0,
    this.lineTotal = 0,
    this.unitCostAtPosting = 0,
    this.trackExpiry = false,
    this.stockOnHand = 0,
  });

  int get gross => (qty * unitPrice).round();

  void recalc() {
    qtyBase = qty * factorToBase;
    final g = gross;
    final net = g - discountAmount;
    taxAmount = ((net * taxRate) / 100).round();
    lineTotal = net + taxAmount;
  }

  factory DocumentItem.fromMap(Map<String, Object?> m) => DocumentItem(
    id: m['id'] as int?,
    documentId: m['document_id'] as int?,
    productId: (m['product_id'] as int?) ?? 0,
    productName: (m['product_name'] as String?) ?? '',
    productCode: (m['product_code'] as String?) ?? '',
    unitId: (m['unit_id'] as int?) ?? 0,
    unitName: (m['unit_name'] as String?) ?? '',
    lotId: m['lot_id'] as int?,
    lotNumber: (m['lot_number'] as String?) ?? '',
    qty: ((m['qty'] as num?) ?? 0).toDouble(),
    factorToBase: ((m['factor_to_base'] as num?) ?? 1).toDouble(),
    qtyBase: ((m['qty_base'] as num?) ?? 0).toDouble(),
    unitPrice: ((m['unit_price'] as num?) ?? 0).round(),
    discountAmount: ((m['discount_amount'] as num?) ?? 0).round(),
    taxRate: ((m['tax_rate'] as num?) ?? 0).toDouble(),
    taxAmount: ((m['tax_amount'] as num?) ?? 0).round(),
    lineTotal: ((m['line_total'] as num?) ?? 0).round(),
    unitCostAtPosting: ((m['unit_cost_at_posting'] as num?) ?? 0).round(),
  );

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'document_id': documentId,
    'product_id': productId,
    'unit_id': unitId,
    'lot_id': lotId,
    'qty': qty,
    'factor_to_base': factorToBase,
    'qty_base': qtyBase,
    'unit_price': unitPrice,
    'discount_amount': discountAmount,
    'tax_rate': taxRate,
    'tax_amount': taxAmount,
    'line_total': lineTotal,
    'unit_cost_at_posting': unitCostAtPosting,
  };
}

class CashAccount {
  int? id;
  String name;
  String accountType;
  int openingBalance;
  bool isActive;
  int balance;

  CashAccount({
    this.id,
    required this.name,
    this.accountType = 'cash',
    this.openingBalance = 0,
    this.isActive = true,
    this.balance = 0,
  });

  factory CashAccount.fromMap(Map<String, Object?> m) => CashAccount(
    id: m['id'] as int?,
    name: (m['name'] as String?) ?? '',
    accountType: (m['account_type'] as String?) ?? 'cash',
    openingBalance: ((m['opening_balance'] as num?) ?? 0).round(),
    isActive: ((m['is_active'] as int?) ?? 1) == 1,
    balance: ((m['balance'] as num?) ?? 0).round(),
  );

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'name': name,
    'account_type': accountType,
    'opening_balance': openingBalance,
    'is_active': isActive ? 1 : 0,
  };
}

class PaymentRecord {
  int? id;
  String paymentNo;
  DateTime paymentDate;
  String direction; // receipt | payment
  String partyType;
  int? partyId;
  String partyName;
  int? cashAccountId;
  String cashAccountName;
  String method;
  int amount;
  String referenceNo;
  String notes;
  DocStatus status;

  PaymentRecord({
    this.id,
    this.paymentNo = '',
    DateTime? paymentDate,
    this.direction = 'receipt',
    this.partyType = 'customer',
    this.partyId,
    this.partyName = '',
    this.cashAccountId,
    this.cashAccountName = '',
    this.method = 'cash',
    this.amount = 0,
    this.referenceNo = '',
    this.notes = '',
    this.status = DocStatus.draft,
  }) : paymentDate = paymentDate ?? DateTime.now();

  factory PaymentRecord.fromMap(Map<String, Object?> m) => PaymentRecord(
    id: m['id'] as int?,
    paymentNo: (m['payment_no'] as String?) ?? '',
    paymentDate: parseDbDate(m['payment_date'] as String?),
    direction: (m['direction'] as String?) ?? 'receipt',
    partyType: (m['party_type'] as String?) ?? 'customer',
    partyId: m['party_id'] as int?,
    partyName: (m['party_name'] as String?) ?? '',
    cashAccountId: m['cash_account_id'] as int?,
    cashAccountName: (m['cash_account_name'] as String?) ?? '',
    method: (m['method'] as String?) ?? 'cash',
    amount: ((m['amount'] as num?) ?? 0).round(),
    referenceNo: (m['reference_no'] as String?) ?? '',
    notes: (m['notes'] as String?) ?? '',
    status: DocStatusX.fromCode((m['status'] as String?) ?? 'draft'),
  );
}

class ExpenseRecord {
  int? id;
  String expenseNo;
  DateTime expenseDate;
  int? categoryId;
  String categoryName;
  int? cashAccountId;
  String cashAccountName;
  String description;
  int amount;
  String notes;
  DocStatus status;

  ExpenseRecord({
    this.id,
    this.expenseNo = '',
    DateTime? expenseDate,
    this.categoryId,
    this.categoryName = '',
    this.cashAccountId,
    this.cashAccountName = '',
    this.description = '',
    this.amount = 0,
    this.notes = '',
    this.status = DocStatus.draft,
  }) : expenseDate = expenseDate ?? DateTime.now();

  factory ExpenseRecord.fromMap(Map<String, Object?> m) => ExpenseRecord(
    id: m['id'] as int?,
    expenseNo: (m['expense_no'] as String?) ?? '',
    expenseDate: parseDbDate(m['expense_date'] as String?),
    categoryId: m['category_id'] as int?,
    categoryName: (m['category_name'] as String?) ?? '',
    cashAccountId: m['cash_account_id'] as int?,
    cashAccountName: (m['cash_account_name'] as String?) ?? '',
    description: (m['description'] as String?) ?? '',
    amount: ((m['amount'] as num?) ?? 0).round(),
    notes: (m['notes'] as String?) ?? '',
    status: DocStatusX.fromCode((m['status'] as String?) ?? 'draft'),
  );
}

class BalanceRow {
  int productId;
  String productCode;
  String productName;
  String unitName;
  int? warehouseId;
  String warehouseName;
  double qtyBase;
  int avgCost;
  double minQty;
  bool trackExpiry;
  int? lotId;
  String lotNumber;
  DateTime? expiryDate;

  BalanceRow({
    required this.productId,
    required this.productCode,
    required this.productName,
    this.unitName = '',
    this.warehouseId,
    this.warehouseName = '',
    this.qtyBase = 0,
    this.avgCost = 0,
    this.minQty = 0,
    this.trackExpiry = false,
    this.lotId,
    this.lotNumber = '',
    this.expiryDate,
  });

  int get value => (qtyBase * avgCost).round();
}

class MovementRow {
  int id;
  DateTime date;
  String movementType;
  String productName;
  String warehouseName;
  String lotNumber;
  double qtyIn;
  double qtyOut;
  double balanceAfter;
  int unitCost;
  String docNo;
  String notes;

  MovementRow({
    required this.id,
    required this.date,
    required this.movementType,
    required this.productName,
    required this.warehouseName,
    this.lotNumber = '',
    this.qtyIn = 0,
    this.qtyOut = 0,
    this.balanceAfter = 0,
    this.unitCost = 0,
    this.docNo = '',
    this.notes = '',
  });

  String get typeLabel => switch (movementType) {
    'PurchaseIn' => 'شراء',
    'SalesOut' => 'بيع',
    'SalesReturn' => 'مرتجع بيع',
    'PurchaseReturn' => 'مرتجع شراء',
    'TransferOut' => 'تحويل صادر',
    'TransferIn' => 'تحويل وارد',
    'AdjustIn' => 'تسوية زيادة',
    'AdjustOut' => 'تسوية عجز',
    'Reversal' => 'عكس قيد',
    _ => movementType,
  };
}

/// Generic table used by every report, the on-screen viewer and the exports.
class ReportTable {
  final String title;
  final String subtitle;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String>? totals;
  final Set<int> numericColumns;
  final Map<String, String> filterLines;

  ReportTable({
    required this.title,
    this.subtitle = '',
    required this.headers,
    required this.rows,
    this.totals,
    this.numericColumns = const {},
    this.filterLines = const {},
  });

  bool get isEmpty => rows.isEmpty;
}

class DashboardData {
  int todaySales;
  int todayPurchases;
  int monthSales;
  int stockValue;
  int receivables;
  int payables;
  int cashBalance;
  int todayInvoices;
  int lowStockCount;
  int expiringCount;
  List<DayPoint> last7Days;
  List<TopProduct> topProducts;
  List<DocumentHeader> recentDocs;
  List<BalanceRow> lowStock;
  List<BalanceRow> expiring;

  DashboardData({
    this.todaySales = 0,
    this.todayPurchases = 0,
    this.monthSales = 0,
    this.stockValue = 0,
    this.receivables = 0,
    this.payables = 0,
    this.cashBalance = 0,
    this.todayInvoices = 0,
    this.lowStockCount = 0,
    this.expiringCount = 0,
    this.last7Days = const [],
    this.topProducts = const [],
    this.recentDocs = const [],
    this.lowStock = const [],
    this.expiring = const [],
  });
}

class DayPoint {
  final DateTime day;
  final int sales;
  DayPoint(this.day, this.sales);
}

class TopProduct {
  final String name;
  final double qty;
  final int total;
  TopProduct(this.name, this.qty, this.total);
}

class AuditEntry {
  final int id;
  final DateTime date;
  final String entityType;
  final String action;
  final String reason;
  AuditEntry(this.id, this.date, this.entityType, this.action, this.reason);
}
