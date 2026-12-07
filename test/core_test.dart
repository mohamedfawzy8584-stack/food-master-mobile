import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_master_mobile/core/export.dart';
import 'package:food_master_mobile/core/db.dart';
import 'package:food_master_mobile/core/format.dart';
import 'package:food_master_mobile/core/models.dart';
import 'package:food_master_mobile/core/repo.dart';
import 'package:food_master_mobile/core/repo_cash.dart';
import 'package:food_master_mobile/core/repo_docs.dart';
import 'package:food_master_mobile/core/repo_reports.dart';
import 'package:food_master_mobile/core/repo_stock.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Repo> _freshRepo() async {
  sqfliteFfiInit();
  final db = await Db.openInMemory(databaseFactoryFfi);
  return Repo(db);
}

Future<Product> _makeProduct(
  Repo repo, {
  String code = 'P1',
  String name = 'أرز',
  bool trackExpiry = false,
}) async {
  final units = await repo.units();
  final carton = units.firstWhere((u) => u.name == 'كرتونة');
  final piece = units.firstWhere((u) => u.name == 'قطعة');
  final id = await repo.saveProduct(Product(
    code: code,
    name: name,
    baseUnitId: piece.id,
    retailPrice: 1500,
    purchasePrice: 1000,
    trackExpiry: trackExpiry,
  ));
  await repo.saveProductUnit(ProductUnit(
    productId: id,
    unitId: carton.id!,
    factorToBase: 12,
    salePrice: 15000,
    purchasePrice: 12000,
  ));
  return (await repo.product(id))!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('schema seeds base data', () async {
    final repo = await _freshRepo();
    expect((await repo.units()).length, greaterThan(3));
    expect((await repo.warehouses()).length, 2);
    expect((await repo.cashAccounts()).length, 2);
    final st = await repo.settings();
    expect(st.currency, 'EGP');
  });

  test('purchase adds stock in base units and sets average cost', () async {
    final repo = await _freshRepo();
    final p = await _makeProduct(repo);
    final wh = (await repo.warehouses()).first;
    final carton = (await repo.units()).firstWhere((u) => u.name == 'كرتونة');
    final supplier = await repo.saveParty(Party(type: 'supplier', name: 'مورد', code: 'S1'));

    final docId = await repo.saveDocument(
      type: DocType.purchaseInvoice,
      date: DateTime.now(),
      partyId: supplier,
      warehouseId: wh.id!,
      items: [
        DocumentItem(
          productId: p.id!,
          unitId: carton.id!,
          qty: 10,
          factorToBase: 12,
          unitPrice: 12000,
        ),
      ],
      post: true,
    );

    final doc = await repo.document(docId);
    expect(doc!.status, DocStatus.posted);
    expect(doc.grandTotal, 120000);

    final balances = await repo.balances();
    expect(balances.length, 1);
    expect(balances.first.qtyBase, 120);

    final after = (await repo.product(p.id!))!;
    expect(after.avgCost, 1000); // 10 EGP per piece

    final movements = await repo.productCard(p.id!);
    expect(movements.length, 1);
    expect(movements.first.qtyIn, 120);
  });

  test('sales invoice takes FEFO stock and records cost of goods', () async {
    final repo = await _freshRepo();
    final p = await _makeProduct(repo, trackExpiry: true);
    final wh = (await repo.warehouses()).first;
    final carton = (await repo.units()).firstWhere((u) => u.name == 'كرتونة');
    final supplier = await repo.saveParty(Party(type: 'supplier', name: 'مورد', code: 'S1'));
    final customer = await repo.saveParty(Party(type: 'customer', name: 'عميل', code: 'C1'));

    final lotOld = await repo.createLot(Lot(
      productId: p.id!,
      lotNumber: 'L-OLD',
      expiryDate: DateTime.now().add(const Duration(days: 20)),
    ));
    final lotNew = await repo.createLot(Lot(
      productId: p.id!,
      lotNumber: 'L-NEW',
      expiryDate: DateTime.now().add(const Duration(days: 200)),
    ));

    // Buy 5 cartons into each lot
    for (final lot in [lotOld, lotNew]) {
      await repo.saveDocument(
        type: DocType.purchaseInvoice,
        date: DateTime.now(),
        partyId: supplier,
        warehouseId: wh.id!,
        items: [
          DocumentItem(
            productId: p.id!,
            unitId: carton.id!,
            lotId: lot,
            qty: 5,
            factorToBase: 12,
            unitPrice: 12000,
          ),
        ],
        post: true,
      );
    }

    final sale = await repo.saveDocument(
      type: DocType.salesInvoice,
      date: DateTime.now(),
      partyId: customer,
      warehouseId: wh.id!,
      items: [
        DocumentItem(
          productId: p.id!,
          unitId: carton.id!,
          qty: 6,
          factorToBase: 12,
          unitPrice: 15000,
          taxRate: 14,
        ),
      ],
      post: true,
    );

    final doc = await repo.document(sale);
    expect(doc!.grandTotal, 90000 + 12600); // 6*150 + 14% tax
    final balances = await repo.balances();
    final total = balances.fold<double>(0, (s, b) => s + b.qtyBase);
    expect(total, 48); // 120 - 72

    final items = await repo.documentItems(sale);
    expect(items.first.unitCostAtPosting, 1000);

    final moves = await repo.productCard(p.id!);
    final salesMoves = moves.where((m) => m.qtyOut > 0).toList();
    expect(salesMoves.fold<double>(0, (s, m) => s + m.qtyOut), 72);
  });

  test('sale above available stock is refused and leaves no movement', () async {
    final repo = await _freshRepo();
    final p = await _makeProduct(repo);
    final wh = (await repo.warehouses()).first;
    final customer = await repo.saveParty(Party(type: 'customer', name: 'عميل', code: 'C1'));

    await expectLater(
      repo.saveDocument(
        type: DocType.salesInvoice,
        date: DateTime.now(),
        partyId: customer,
        warehouseId: wh.id!,
        items: [DocumentItem(productId: p.id!, unitId: 1, qty: 3, factorToBase: 1, unitPrice: 1500)],
        post: true,
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(await repo.productCard(p.id!), isEmpty);
  });

  test('duplicate product code is refused', () async {
    final repo = await _freshRepo();
    await _makeProduct(repo);
    await expectLater(
      repo.saveProduct(Product(code: 'P1', name: 'صنف آخر', baseUnitId: 1)),
      throwsA(isA<ValidationException>()),
    );
  });

  test('partial payment leaves a correct remaining balance', () async {
    final repo = await _freshRepo();
    final p = await _makeProduct(repo);
    final wh = (await repo.warehouses()).first;
    final customer = await repo.saveParty(Party(type: 'customer', name: 'عميل', code: 'C1'));
    final supplier = await repo.saveParty(Party(type: 'supplier', name: 'مورد', code: 'S1'));
    await repo.saveDocument(
      type: DocType.purchaseInvoice,
      date: DateTime.now(),
      partyId: supplier,
      warehouseId: wh.id!,
      items: [DocumentItem(productId: p.id!, unitId: 1, qty: 500, factorToBase: 1, unitPrice: 1000)],
      post: true,
    );
    final docId = await repo.saveDocument(
      type: DocType.salesInvoice,
      date: DateTime.now(),
      partyId: customer,
      warehouseId: wh.id!,
      items: [DocumentItem(productId: p.id!, unitId: 1, qty: 100, factorToBase: 1, unitPrice: 1500)],
      paidAmount: 50000,
      post: true,
    );
    final doc = await repo.document(docId);
    expect(doc!.grandTotal, 150000);
    expect(doc.paidTotal, 50000);
    expect(await repo.partyBalance(customer, 'customer'), 100000);

    final payments = await repo.payments();
    expect(payments.length, 1);
    expect(payments.first.amount, 50000);
  });

  test('receipt voucher reduces the customer balance', () async {
    final repo = await _freshRepo();
    final p = await _makeProduct(repo);
    final wh = (await repo.warehouses()).first;
    final customer = await repo.saveParty(Party(type: 'customer', name: 'عميل', code: 'C1'));
    final supplier = await repo.saveParty(Party(type: 'supplier', name: 'مورد', code: 'S1'));
    await repo.saveDocument(
      type: DocType.purchaseInvoice,
      date: DateTime.now(),
      partyId: supplier,
      warehouseId: wh.id!,
      items: [DocumentItem(productId: p.id!, unitId: 1, qty: 50, factorToBase: 1, unitPrice: 1000)],
      post: true,
    );
    final docId = await repo.saveDocument(
      type: DocType.salesInvoice,
      date: DateTime.now(),
      partyId: customer,
      warehouseId: wh.id!,
      items: [DocumentItem(productId: p.id!, unitId: 1, qty: 10, factorToBase: 1, unitPrice: 1500)],
      post: true,
    );
    expect(await repo.partyBalance(customer, 'customer'), 15000);

    final accounts = await repo.cashAccounts();
    await repo.savePayment(
      direction: 'receipt',
      partyType: 'customer',
      partyId: customer,
      date: DateTime.now(),
      cashAccountId: accounts.first.id!,
      amount: 15000,
      allocations: {docId: 15000},
    );
    expect(await repo.partyBalance(customer, 'customer'), 0);
    expect(await repo.cashBalance(accounts.first.id!), 15000);
  });

  test('transfer moves stock between warehouses without changing the total', () async {
    final repo = await _freshRepo();
    final p = await _makeProduct(repo);
    final whs = await repo.warehouses();
    final supplier = await repo.saveParty(Party(type: 'supplier', name: 'مورد', code: 'S1'));
    await repo.saveDocument(
      type: DocType.purchaseInvoice,
      date: DateTime.now(),
      partyId: supplier,
      warehouseId: whs[0].id!,
      items: [DocumentItem(productId: p.id!, unitId: 1, qty: 50, factorToBase: 1, unitPrice: 1000)],
      post: true,
    );
    await repo.saveDocument(
      type: DocType.transfer,
      date: DateTime.now(),
      warehouseId: whs[0].id!,
      toWarehouseId: whs[1].id!,
      items: [DocumentItem(productId: p.id!, unitId: 1, qty: 20, factorToBase: 1, unitPrice: 0)],
      post: true,
    );
    final all = await repo.balances();
    expect(all.fold<double>(0, (s, b) => s + b.qtyBase), 50);
    final w2 = all.where((b) => b.warehouseId == whs[1].id).fold<double>(0, (s, b) => s + b.qtyBase);
    expect(w2, 20);
  });

  test('adjustment records the difference as a movement', () async {
    final repo = await _freshRepo();
    final p = await _makeProduct(repo);
    final whs = await repo.warehouses();
    final supplier = await repo.saveParty(Party(type: 'supplier', name: 'مورد', code: 'S1'));
    await repo.saveDocument(
      type: DocType.purchaseInvoice,
      date: DateTime.now(),
      partyId: supplier,
      warehouseId: whs[0].id!,
      items: [DocumentItem(productId: p.id!, unitId: 1, qty: 30, factorToBase: 1, unitPrice: 1000)],
      post: true,
    );
    await repo.saveDocument(
      type: DocType.adjustment,
      date: DateTime.now(),
      warehouseId: whs[0].id!,
      notes: 'جرد',
      items: [DocumentItem(productId: p.id!, unitId: 1, qty: 27, factorToBase: 1, unitPrice: 0)],
      post: true,
    );
    final all = await repo.balances();
    expect(all.first.qtyBase, 27);
  });

  test('cancelling a posted invoice reverses the stock', () async {
    final repo = await _freshRepo();
    final p = await _makeProduct(repo);
    final wh = (await repo.warehouses()).first;
    final customer = await repo.saveParty(Party(type: 'customer', name: 'عميل', code: 'C1'));
    final supplier = await repo.saveParty(Party(type: 'supplier', name: 'مورد', code: 'S1'));
    await repo.saveDocument(
      type: DocType.purchaseInvoice,
      date: DateTime.now(),
      partyId: supplier,
      warehouseId: wh.id!,
      items: [DocumentItem(productId: p.id!, unitId: 1, qty: 40, factorToBase: 1, unitPrice: 1000)],
      post: true,
    );
    final saleId = await repo.saveDocument(
      type: DocType.salesInvoice,
      date: DateTime.now(),
      partyId: customer,
      warehouseId: wh.id!,
      items: [DocumentItem(productId: p.id!, unitId: 1, qty: 10, factorToBase: 1, unitPrice: 1500)],
      post: true,
    );
    await repo.cancelDocument(saleId);
    final all = await repo.balances();
    expect(all.fold<double>(0, (s, b) => s + b.qtyBase), 40);
    final doc = await repo.document(saleId);
    expect(doc!.status, DocStatus.cancelled);
  });

  test('reports and dashboard produce numbers that add up', () async {
    final repo = await _freshRepo();
    final p = await _makeProduct(repo);
    final wh = (await repo.warehouses()).first;
    final customer = await repo.saveParty(Party(type: 'customer', name: 'عميل', code: 'C1'));
    final supplier = await repo.saveParty(Party(type: 'supplier', name: 'مورد', code: 'S1'));
    await repo.saveDocument(
      type: DocType.purchaseInvoice,
      date: DateTime.now(),
      partyId: supplier,
      warehouseId: wh.id!,
      items: [DocumentItem(productId: p.id!, unitId: 1, qty: 100, factorToBase: 1, unitPrice: 1000)],
      post: true,
    );
    for (var i = 0; i < 3; i++) {
      await repo.saveDocument(
        type: DocType.salesInvoice,
        date: DateTime.now(),
        partyId: customer,
        warehouseId: wh.id!,
        items: [DocumentItem(productId: p.id!, unitId: 1, qty: 5, factorToBase: 1, unitPrice: 1500)],
        post: true,
      );
    }
    final dash = await repo.dashboard();
    expect(dash.todaySales, 3 * 7500);
    expect(dash.receivables, 3 * 7500);
    expect(dash.todayInvoices, 3);

    final summary = await repo.salesSummary(from: DateTime.now(), to: DateTime.now());
    expect(summary.rows.length, 1);
    expect(summary.totals![3], '225.00');

    final profit = await repo.profitReport(from: DateTime.now(), to: DateTime.now());
    expect(profit.rows.firstWhere((r) => r[0] == 'مجمل الربح')[1], '75.00');
  });

  test('money formatting and parsing round trip', () {
    expect(fmtMoney(123456), '1,234.56');
    expect(parseMoney('1,234.56'), 123456);
    expect(parseMoney('١٢٣'), 0); // arabic-indic digits are not parsed silently
    expect(fmtQty(12), '12');
    expect(fmtQty(12.5), '12.5');
  });

  test('backup restore swaps the database file and rejects a junk file', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('fm_restore');
    final dbPath = p.join(dir.path, 'food_master.db');

    final db1 = await Db.openFile(dbPath);
    await _makeProduct(Repo(db1), code: 'OLD', name: 'منتج قديم');
    await db1.close();

    final safety = p.join(dir.path, 'safety.db');
    await File(dbPath).copy(safety);

    final db2 = await Db.openFile(dbPath);
    final repo2 = Repo(db2);
    await _makeProduct(repo2, code: 'NEW', name: 'منتج جديد');
    expect((await repo2.products()).map((e) => e.code), contains('NEW'));
    await db2.close();

    final db3 = await Db.openFile(dbPath);
    await restoreDatabase(Repo(db3), safety, safetyBackupPath: safety);

    final db4 = await Db.openFile(dbPath);
    final codes = (await Repo(db4).products()).map((e) => e.code).toList();
    expect(codes, contains('OLD'));
    expect(codes, isNot(contains('NEW')));
    await db4.close();

    final junk = p.join(dir.path, 'junk.db');
    await File(junk).writeAsString('not a database at all');
    final db5 = await Db.openFile(dbPath);
    await expectLater(
      () => restoreDatabase(Repo(db5), junk, safetyBackupPath: safety),
      throwsA(isA<ValidationException>()),
    );
    await db5.close();
  });

  test('barcode lookup resolves a scanned code to the right product', () async {
    final repo = await _freshRepo();
    final units = await repo.units();
    final piece = units.firstWhere((u) => u.name == 'قطعة');
    final id = await repo.saveProduct(Product(
      code: 'BC1',
      name: 'شيبسي كبير',
      barcode: '6221031001',
      baseUnitId: piece.id,
      purchasePrice: 1000,
      retailPrice: 1500,
      wholesalePrice: 1400,
    ));

    final found = await repo.productByBarcode('6221031001');
    expect(found?.id, id);
    expect(found?.name, 'شيبسي كبير');

    // Codes are matched against the product code too, so an old label still works.
    final byCode = await repo.productByBarcode('BC1');
    expect(byCode?.id, id);

    // An unknown code must come back empty so the screen can say so clearly.
    expect(await repo.productByBarcode('0000000000000'), isNull);
  });
}
