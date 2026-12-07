import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_master_mobile/core/db.dart';
import 'package:food_master_mobile/core/models.dart';
import 'package:food_master_mobile/core/repo.dart';
import 'package:food_master_mobile/core/repo_cash.dart';
import 'package:food_master_mobile/core/repo_docs.dart';
import 'package:food_master_mobile/core/repo_stock.dart';
import 'package:food_master_mobile/main.dart';
import 'package:food_master_mobile/ui/cash.dart';
import 'package:food_master_mobile/ui/dashboard.dart';
import 'package:food_master_mobile/ui/documents.dart';
import 'package:food_master_mobile/ui/inventory.dart';
import 'package:food_master_mobile/ui/master.dart';
import 'package:food_master_mobile/ui/reports.dart';
import 'package:food_master_mobile/ui/scanner.dart';
import 'package:food_master_mobile/ui/settings.dart';
import 'package:food_master_mobile/ui/theme.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Seeds a realistic demo company so the screenshots show real screens with
/// real computed numbers (nothing is hard-coded in the app itself).
Future<Repo> seedDemo() async {
  sqfliteFfiInit();
  final db = await Db.openInMemory(databaseFactoryFfi);
  final repo = Repo(db);
  final units = await repo.units();
  final piece = units.firstWhere((u) => u.name == 'قطعة');
  final carton = units.firstWhere((u) => u.name == 'كرتونة');
  final kg = units.firstWhere((u) => u.name == 'كيلوجرام');
  final cats = await repo.categories();
  final food = cats.firstWhere((c) => c.name == 'مواد غذائية');
  final drinks = cats.firstWhere((c) => c.name == 'مشروبات');
  final whs = await repo.warehouses();

  final products = <Product>[
    Product(code: '1001', barcode: '6221031001', name: 'أرز مصري فاخر 5 كجم', categoryId: food.id,
        baseUnitId: piece.id, purchasePrice: 4200, retailPrice: 5500, wholesalePrice: 5100, minQty: 40),
    Product(code: '1002', barcode: '6221031002', name: 'سكر ناعم 1 كجم', categoryId: food.id,
        baseUnitId: piece.id, purchasePrice: 2400, retailPrice: 3100, minQty: 50),
    Product(code: '1003', barcode: '6221031003', name: 'زيت ذرة 1 لتر', categoryId: food.id,
        baseUnitId: piece.id, purchasePrice: 4800, retailPrice: 6200, minQty: 30),
    Product(code: '1004', barcode: '6221031004', name: 'شاي كشري 250 جم', categoryId: drinks.id,
        baseUnitId: piece.id, purchasePrice: 1800, retailPrice: 2500, minQty: 25),
    Product(code: '1005', barcode: '6221031005', name: 'عصير مانجو 1 لتر', categoryId: drinks.id,
        baseUnitId: piece.id, purchasePrice: 1500, retailPrice: 2200, minQty: 20),
    Product(code: '1006', name: 'دقيق فاخر 10 كجم', categoryId: food.id, baseUnitId: kg.id,
        purchasePrice: 900, retailPrice: 1300, minQty: 100),
  ];
  final ids = <int>[];
  for (final p in products) {
    final id = await repo.saveProduct(p);
    ids.add(id);
    if (p.code == '1001') {
      await repo.saveProductUnit(ProductUnit(
        productId: id,
        unitId: carton.id!,
        factorToBase: 12,
        salePrice: 62000,
        purchasePrice: 48000,
      ));
    }
  }

  final customer1 = await repo.saveParty(Party(
    type: 'customer',
    name: 'سوبر ماركت النور',
    code: 'C-1',
    phone: '01001234567',
    area: 'الجيزة',
    openingBalance: 0,
  ));
  final customer2 = await repo.saveParty(Party(
    type: 'customer',
    name: 'بقالة الأمانة',
    code: 'C-2',
    phone: '01109876543',
    area: 'فيصل',
  ));
  final supplier = await repo.saveParty(Party(
    type: 'supplier',
    name: 'شركة الدلتا للتوزيع',
    code: 'S-1',
    phone: '0223456789',
    area: 'القاهرة',
  ));

  // Opening purchase
  await repo.saveDocument(
    type: DocType.purchaseInvoice,
    date: DateTime.now().subtract(const Duration(days: 12)),
    partyId: supplier,
    warehouseId: whs[0].id!,
    notes: 'بضاعة أول المدة',
    items: [
      DocumentItem(productId: ids[0], unitId: piece.id!, qty: 120, factorToBase: 1, unitPrice: 4200),
      DocumentItem(productId: ids[1], unitId: piece.id!, qty: 200, factorToBase: 1, unitPrice: 2400),
      DocumentItem(productId: ids[2], unitId: piece.id!, qty: 90, factorToBase: 1, unitPrice: 4800),
      DocumentItem(productId: ids[3], unitId: piece.id!, qty: 60, factorToBase: 1, unitPrice: 1800),
      DocumentItem(productId: ids[4], unitId: piece.id!, qty: 45, factorToBase: 1, unitPrice: 1500),
      DocumentItem(productId: ids[5], unitId: kg.id!, qty: 150, factorToBase: 1, unitPrice: 900),
    ],
    paidAmount: 800000,
    post: true,
  );

  // A few sales over the last days
  final sales = [
    [0, 6, 15000, 0],
    [1, 3, 26000, 1000],
    [2, 9, 21000, 0],
    [3, 4, 32000, 2000],
    [4, 2, 12000, 0],
  ];
  for (final s in sales) {
    await repo.saveDocument(
      type: DocType.salesInvoice,
      date: DateTime.now().subtract(Duration(days: s[0])),
      partyId: s[0].isEven ? customer1 : customer2,
      warehouseId: whs[0].id!,
      items: [
        DocumentItem(productId: ids[1], unitId: piece.id!, qty: s[1].toDouble(), factorToBase: 1, unitPrice: 3100, discountAmount: s[3]),
        DocumentItem(productId: ids[3], unitId: piece.id!, qty: 5, factorToBase: 1, unitPrice: 2500),
        DocumentItem(productId: ids[5], unitId: kg.id!, qty: 12, factorToBase: 1, unitPrice: 1300),
      ],
      paidAmount: s[0] == 0 ? 0 : 20000,
      post: true,
    );
  }

  final accounts = await repo.cashAccounts();
  await repo.saveCashAccount(CashAccount(id: accounts.first.id, name: accounts.first.name, openingBalance: 3000000));
  await repo.savePayment(
    direction: 'receipt',
    partyType: 'customer',
    partyId: customer1,
    date: DateTime.now(),
    cashAccountId: accounts.first.id!,
    amount: 15000,
    notes: 'دفعة تحت الحساب',
  );
  await repo.saveExpense(
    date: DateTime.now().subtract(const Duration(days: 2)),
    categoryId: (await repo.expenseCategories()).first.id,
    cashAccountId: accounts.first.id!,
    description: 'إيجار المخزن - شهر ديسمبر',
    amount: 450000,
  );
  return repo;
}

Widget harness(Repo repo, AppSettings settings, Widget child) {
  return AppScope(
    repo: repo,
    settings: settings,
    refresh: ValueNotifier<int>(0),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        appBar: AppBar(
          title: const Text('FOOD MASTER ERP'),
        ),
        body: child,
      ),
    ),
  );
}

Future<void> loadFonts() async {
  final iconFont = File('${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (iconFont.existsSync()) {
    final loader = FontLoader('MaterialIcons');
    loader.addFont(Future.value(ByteData.view(iconFont.readAsBytesSync().buffer)));
    await loader.load();
  }
  for (final entry in {
    'Tajawal': ['assets/fonts/Tajawal-Regular.ttf', 'assets/fonts/Tajawal-Medium.ttf', 'assets/fonts/Tajawal-Bold.ttf'],
  }.entries) {
    final loader = FontLoader(entry.key);
    for (final path in entry.value) {
      final bytes = File(path).readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await loadFonts();
  });

  Future<void> shoot(
    WidgetTester tester,
    String name,
    Widget page, {
    Size size = const Size(393, 852),
    double scrollBy = 0,
  }) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    late Repo repo;
    late AppSettings settings;
    await tester.runAsync(() async {
      repo = await seedDemo();
      settings = await repo.settings();
    });
    await tester.pumpWidget(harness(repo, settings, page));
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    if (scrollBy != 0) {
      await tester.drag(find.byType(ListView).first, Offset(0, -scrollBy));
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
        await tester.pump(const Duration(milliseconds: 50));
      }
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
  }

  testWidgets('01 dashboard', (tester) async {
    await shoot(tester, '01_dashboard', const DashboardPage());
  });

  testWidgets('02 invoices list', (tester) async {
    await shoot(tester, '02_invoices', const DocumentListBody(type: DocType.salesInvoice));
  });

  testWidgets('03 new sale', (tester) async {
    await shoot(tester, '03_new_sale', const DocumentEditorPage(type: DocType.salesInvoice));
  });

  testWidgets('04 stock', (tester) async {
    await shoot(tester, '04_stock', const StockBalancesBody());
  });

  testWidgets('05 products', (tester) async {
    await shoot(tester, '05_products', const ProductsPage());
  });

  testWidgets('06 reports', (tester) async {
    await shoot(tester, '06_reports', const ReportsPage());
  });

  testWidgets('07 cash', (tester) async {
    await shoot(tester, '07_cash', const CashPage());
  });

  testWidgets('08 customers', (tester) async {
    await shoot(tester, '08_customers', const PartiesPage(type: 'customer'));
  });

  testWidgets('09 more', (tester) async {
    await shoot(tester, '09_more', const MorePage());
  });

  testWidgets('10 settings restore', (tester) async {
    await shoot(tester, '10_settings', const SettingsPage(), scrollBy: 620);
  });

  testWidgets('11 scanner opened from the invoice', (tester) async {
    BarcodeScannerPage.debugPreviewOverride = const ColoredBox(color: Colors.black);
    addTearDown(() => BarcodeScannerPage.debugPreviewOverride = null);
    await tester.runAsync(() async {
      final repo = await seedDemo();
      final settings = await repo.settings();
      await tester.pumpWidget(
        harness(repo, settings, const DocumentEditorPage(type: DocType.salesInvoice)),
      );
    });
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.tap(find.byTooltip('قراءة باركود بالكاميرا').first);
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/11_scanner.png'));
  });
}
