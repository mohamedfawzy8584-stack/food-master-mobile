import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/db.dart';
import 'core/models.dart';
import 'core/repo.dart';
import 'ui/cash.dart';
import 'ui/dashboard.dart';
import 'ui/documents.dart';
import 'ui/inventory.dart';
import 'ui/master.dart';
import 'ui/reports.dart';
import 'ui/settings.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await Db.openApp();
  final repo = Repo(db);
  final settings = await repo.settings();
  runApp(AppRoot(repo: repo, settings: settings));
}

/// Root of the app. Holds the live database handle so that restoring a backup
/// can swap in a freshly opened database and rebuild every screen.
class AppRoot extends StatefulWidget {
  final Repo repo;
  final AppSettings settings;

  const AppRoot({super.key, required this.repo, required this.settings});

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  late Repo _repo = widget.repo;
  late AppSettings _settings = widget.settings;
  Key _key = UniqueKey();

  /// Reopens the database file and rebuilds the whole app from scratch.
  Future<void> _reload() async {
    final db = await Db.openApp();
    final repo = Repo(db);
    final settings = await repo.settings();
    if (!mounted) return;
    setState(() {
      _repo = repo;
      _settings = settings;
      _key = UniqueKey();
    });
  }

  @override
  Widget build(BuildContext context) => FoodMasterApp(
    key: _key,
    repo: _repo,
    settings: _settings,
    reload: _reload,
  );
}

/// Makes the repository and company settings available to every screen and
/// notifies listeners when data changes so lists refresh.
class AppScope extends InheritedNotifier<ValueNotifier<int>> {
  final Repo repo;
  final AppSettings settings;
  final Future<void> Function()? reload;

  const AppScope({
    super.key,
    required this.repo,
    required this.settings,
    required ValueNotifier<int> refresh,
    required super.child,
    this.reload,
  }) : super(notifier: refresh);

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing');
    return scope!;
  }

  static Repo repoOf(BuildContext context) => of(context).repo;

  /// Rebuilds the app after the database file was replaced (restore).
  static Future<void> reloadApp(BuildContext context) async {
    await of(context).reload?.call();
  }

  void refresh() => notifier!.value++;
}

class FoodMasterApp extends StatefulWidget {
  final Repo repo;
  final AppSettings settings;
  final Future<void> Function()? reload;

  const FoodMasterApp({
    super.key,
    required this.repo,
    required this.settings,
    this.reload,
  });

  @override
  State<FoodMasterApp> createState() => _FoodMasterAppState();
}

class _FoodMasterAppState extends State<FoodMasterApp> {
  late final ValueNotifier<int> _refresh = ValueNotifier<int>(0);

  @override
  Widget build(BuildContext context) {
    return AppScope(
      repo: widget.repo,
      settings: widget.settings,
      refresh: _refresh,
      reload: widget.reload,
      child: MaterialApp(
        title: 'FOOD MASTER ERP',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const AppShell(),
      ),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  static const _titles = ['لوحة التحكم', 'الفواتير والمستندات', 'المخزون', 'التقارير', 'المزيد'];

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: C.gold,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.restaurant_menu_rounded, size: 18, color: C.navy),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_titles[_index], style: const TextStyle(fontSize: 16)),
                Text(
                  scope.settings.companyName,
                  style: const TextStyle(fontSize: 10.5, color: Color(0xFFB9C4D2)),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh_rounded, size: 20),
            onPressed: () => scope.refresh(),
          ),
        ],
      ),
      body: IndexedStack(
        index: _index,
        children: const [
          DashboardPage(),
          DocumentsHubPage(),
          InventoryPage(),
          ReportsPage(),
          MorePage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard_rounded),
            label: 'الرئيسية',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'الفواتير',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2_rounded),
            label: 'المخزون',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart_rounded),
            label: 'التقارير',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_rounded),
            selectedIcon: Icon(Icons.menu_open_rounded),
            label: 'المزيد',
          ),
        ],
      ),
    );
  }
}

/// Everything that is not one of the four main tabs: master data, cash,
/// settings and backup.
class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final items = <_MenuItem>[
      _MenuItem('الأصناف', 'المنتجات والأسعار والوحدات', Icons.local_grocery_store_outlined,
          () => pushPage(context, const ProductsPage())),
      _MenuItem('التصنيفات والوحدات', 'تصنيفات الأصناف ووحدات القياس', Icons.category_outlined,
          () => pushPage(context, const CategoriesUnitsPage())),
      _MenuItem('العملاء', 'بيانات العملاء والأرصدة', Icons.people_outline,
          () => pushPage(context, const PartiesPage(type: 'customer'))),
      _MenuItem('الموردون', 'بيانات الموردين والأرصدة', Icons.local_shipping_outlined,
          () => pushPage(context, const PartiesPage(type: 'supplier'))),
      _MenuItem('المخازن', 'المخازن والعناوين', Icons.warehouse_outlined,
          () => pushPage(context, const WarehousesPage())),
      _MenuItem('الخزينة والسندات', 'قبض وصرف وأرصدة الخزائن', Icons.account_balance_wallet_outlined,
          () => pushPage(context, const CashPage())),
      _MenuItem('المصروفات', 'مصروفات تشغيلية بالتصنيف', Icons.payments_outlined,
          () => pushPage(context, const ExpensesPage())),
      _MenuItem('كشف حساب', 'حركة عميل أو مورد', Icons.description_outlined,
          () => pushPage(context, const StatementPickerPage())),
      _MenuItem('سجل التدقيق', 'كل عمليات الإنشاء والترحيل والإلغاء', Icons.history_rounded,
          () => pushPage(context, const AuditPage())),
      _MenuItem('الإعدادات والنسخ الاحتياطي', 'بيانات الشركة والنسخ الاحتياطي', Icons.settings_outlined,
          () => pushPage(context, const SettingsPage())),
    ];
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        AppCard(
          color: C.navy,
          child: Row(
            children: [
              const Icon(Icons.offline_bolt_rounded, color: C.gold, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      scope.settings.companyName,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    const Text(
                      'يعمل بدون إنترنت - قاعدة بيانات SQLite محلية',
                      style: TextStyle(color: Color(0xFFB9C4D2), fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ...items.map(
          (m) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              onTap: m.onTap,
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: C.goldSoft,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(m.icon, size: 19, color: C.navy),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.title, style: kTitleStyle),
                        Text(m.subtitle, style: kMutedStyle),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_left_rounded, color: C.muted),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Text(
            'FOOD MASTER ERP - إصدار الموبايل 1.0.0',
            style: const TextStyle(fontSize: 11, color: C.muted),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

class _MenuItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  _MenuItem(this.title, this.subtitle, this.icon, this.onTap);
}

void pushPage(BuildContext context, Widget page) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
}
