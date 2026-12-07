import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// SQLite schema and bootstrap for FOOD MASTER MOBILE.
class Db {
  static const int schemaVersion = 1;

  static const List<String> statements = [
    '''CREATE TABLE settings(
      id INTEGER PRIMARY KEY CHECK(id = 1),
      company_name TEXT NOT NULL DEFAULT '',
      address TEXT NOT NULL DEFAULT '',
      phone TEXT NOT NULL DEFAULT '',
      tax_number TEXT NOT NULL DEFAULT '',
      currency TEXT NOT NULL DEFAULT 'EGP',
      tax_enabled INTEGER NOT NULL DEFAULT 0,
      default_tax_rate REAL NOT NULL DEFAULT 0,
      allow_negative_stock INTEGER NOT NULL DEFAULT 0,
      expiry_alert_days INTEGER NOT NULL DEFAULT 30,
      costing_method TEXT NOT NULL DEFAULT 'MAVG'
    )''',
    '''CREATE TABLE warehouses(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      code TEXT NOT NULL UNIQUE,
      name TEXT NOT NULL,
      address TEXT NOT NULL DEFAULT '',
      manager TEXT NOT NULL DEFAULT '',
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL
    )''',
    '''CREATE TABLE categories(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL UNIQUE,
      parent_id INTEGER REFERENCES categories(id)
    )''',
    '''CREATE TABLE units(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL UNIQUE,
      symbol TEXT NOT NULL DEFAULT ''
    )''',
    '''CREATE TABLE products(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      code TEXT NOT NULL UNIQUE,
      barcode TEXT,
      name TEXT NOT NULL,
      alt_name TEXT NOT NULL DEFAULT '',
      category_id INTEGER REFERENCES categories(id),
      brand TEXT NOT NULL DEFAULT '',
      base_unit_id INTEGER REFERENCES units(id),
      purchase_price INTEGER NOT NULL DEFAULT 0,
      retail_price INTEGER NOT NULL DEFAULT 0,
      wholesale_price INTEGER NOT NULL DEFAULT 0,
      min_qty REAL NOT NULL DEFAULT 0,
      reorder_qty REAL NOT NULL DEFAULT 0,
      default_tax_rate REAL NOT NULL DEFAULT 0,
      track_expiry INTEGER NOT NULL DEFAULT 0,
      avg_cost INTEGER NOT NULL DEFAULT 0,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )''',
    '''CREATE UNIQUE INDEX idx_products_barcode ON products(barcode) WHERE barcode IS NOT NULL AND barcode <> '' ''',
    'CREATE INDEX idx_products_name ON products(name)',
    '''CREATE TABLE product_units(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
      unit_id INTEGER NOT NULL REFERENCES units(id),
      factor_to_base REAL NOT NULL CHECK(factor_to_base > 0),
      barcode TEXT,
      sale_price INTEGER NOT NULL DEFAULT 0,
      purchase_price INTEGER NOT NULL DEFAULT 0,
      UNIQUE(product_id, unit_id)
    )''',
    '''CREATE TABLE parties(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      party_type TEXT NOT NULL CHECK(party_type IN ('customer','supplier')),
      code TEXT NOT NULL UNIQUE,
      name TEXT NOT NULL,
      phone TEXT NOT NULL DEFAULT '',
      email TEXT NOT NULL DEFAULT '',
      address TEXT NOT NULL DEFAULT '',
      area TEXT NOT NULL DEFAULT '',
      tax_number TEXT NOT NULL DEFAULT '',
      credit_limit INTEGER NOT NULL DEFAULT 0,
      payment_terms_days INTEGER NOT NULL DEFAULT 0,
      opening_balance INTEGER NOT NULL DEFAULT 0,
      notes TEXT NOT NULL DEFAULT '',
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL
    )''',
    'CREATE INDEX idx_parties_type ON parties(party_type)',
    '''CREATE TABLE lots(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      product_id INTEGER NOT NULL REFERENCES products(id),
      lot_number TEXT NOT NULL,
      production_date TEXT,
      expiry_date TEXT,
      supplier_id INTEGER REFERENCES parties(id),
      created_at TEXT NOT NULL,
      UNIQUE(product_id, lot_number)
    )''',
    'CREATE INDEX idx_lots_expiry ON lots(expiry_date)',
    '''CREATE TABLE stock_balances(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      warehouse_id INTEGER NOT NULL REFERENCES warehouses(id),
      product_id INTEGER NOT NULL REFERENCES products(id),
      lot_id INTEGER REFERENCES lots(id),
      qty_base REAL NOT NULL DEFAULT 0,
      UNIQUE(warehouse_id, product_id, lot_id)
    )''',
    'CREATE INDEX idx_bal_prod ON stock_balances(product_id)',
    '''CREATE TABLE documents(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      doc_type TEXT NOT NULL,
      doc_no TEXT NOT NULL UNIQUE,
      doc_date TEXT NOT NULL,
      party_type TEXT,
      party_id INTEGER,
      warehouse_id INTEGER NOT NULL REFERENCES warehouses(id),
      to_warehouse_id INTEGER,
      status TEXT NOT NULL DEFAULT 'draft',
      subtotal INTEGER NOT NULL DEFAULT 0,
      discount_total INTEGER NOT NULL DEFAULT 0,
      tax_total INTEGER NOT NULL DEFAULT 0,
      additional_costs INTEGER NOT NULL DEFAULT 0,
      grand_total INTEGER NOT NULL DEFAULT 0,
      paid_total INTEGER NOT NULL DEFAULT 0,
      payment_method TEXT NOT NULL DEFAULT 'cash',
      notes TEXT NOT NULL DEFAULT '',
      supplier_invoice_no TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL,
      posted_at TEXT,
      cancelled_at TEXT,
      original_id INTEGER
    )''',
    'CREATE INDEX idx_doc_type_date ON documents(doc_type, doc_date)',
    'CREATE INDEX idx_doc_party ON documents(party_type, party_id)',
    'CREATE INDEX idx_doc_status ON documents(status)',
    '''CREATE TABLE document_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      document_id INTEGER NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
      product_id INTEGER NOT NULL REFERENCES products(id),
      unit_id INTEGER NOT NULL REFERENCES units(id),
      lot_id INTEGER REFERENCES lots(id),
      qty REAL NOT NULL CHECK(qty >= 0),
      factor_to_base REAL NOT NULL DEFAULT 1,
      qty_base REAL NOT NULL DEFAULT 0,
      unit_price INTEGER NOT NULL DEFAULT 0,
      discount_amount INTEGER NOT NULL DEFAULT 0,
      tax_rate REAL NOT NULL DEFAULT 0,
      tax_amount INTEGER NOT NULL DEFAULT 0,
      line_total INTEGER NOT NULL DEFAULT 0,
      unit_cost_at_posting INTEGER NOT NULL DEFAULT 0
    )''',
    'CREATE INDEX idx_items_doc ON document_items(document_id)',
    'CREATE INDEX idx_items_prod ON document_items(product_id)',
    '''CREATE TABLE cash_accounts(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      account_type TEXT NOT NULL DEFAULT 'cash',
      opening_balance INTEGER NOT NULL DEFAULT 0,
      is_active INTEGER NOT NULL DEFAULT 1
    )''',
    '''CREATE TABLE payments(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      payment_no TEXT NOT NULL UNIQUE,
      payment_date TEXT NOT NULL,
      direction TEXT NOT NULL CHECK(direction IN ('receipt','payment')),
      party_type TEXT NOT NULL,
      party_id INTEGER NOT NULL,
      cash_account_id INTEGER NOT NULL REFERENCES cash_accounts(id),
      method TEXT NOT NULL DEFAULT 'cash',
      amount INTEGER NOT NULL CHECK(amount > 0),
      reference_no TEXT NOT NULL DEFAULT '',
      notes TEXT NOT NULL DEFAULT '',
      status TEXT NOT NULL DEFAULT 'draft',
      created_at TEXT NOT NULL,
      posted_at TEXT
    )''',
    '''CREATE TABLE payment_allocations(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      payment_id INTEGER NOT NULL REFERENCES payments(id) ON DELETE CASCADE,
      document_id INTEGER NOT NULL REFERENCES documents(id),
      allocated_amount INTEGER NOT NULL
    )''',
    '''CREATE TABLE expense_categories(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL UNIQUE
    )''',
    '''CREATE TABLE expenses(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      expense_no TEXT NOT NULL UNIQUE,
      expense_date TEXT NOT NULL,
      category_id INTEGER REFERENCES expense_categories(id),
      cash_account_id INTEGER NOT NULL REFERENCES cash_accounts(id),
      description TEXT NOT NULL DEFAULT '',
      amount INTEGER NOT NULL CHECK(amount > 0),
      notes TEXT NOT NULL DEFAULT '',
      status TEXT NOT NULL DEFAULT 'draft',
      created_at TEXT NOT NULL,
      posted_at TEXT
    )''',
    '''CREATE TABLE stock_movements(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      movement_date TEXT NOT NULL,
      movement_type TEXT NOT NULL,
      document_id INTEGER REFERENCES documents(id),
      product_id INTEGER NOT NULL REFERENCES products(id),
      warehouse_id INTEGER NOT NULL REFERENCES warehouses(id),
      lot_id INTEGER REFERENCES lots(id),
      qty_in REAL NOT NULL DEFAULT 0,
      qty_out REAL NOT NULL DEFAULT 0,
      balance_after REAL NOT NULL DEFAULT 0,
      unit_cost INTEGER NOT NULL DEFAULT 0,
      notes TEXT NOT NULL DEFAULT ''
    )''',
    'CREATE INDEX idx_mov_prod ON stock_movements(product_id, movement_date)',
    'CREATE INDEX idx_mov_doc ON stock_movements(document_id)',
    '''CREATE TABLE audit_log(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      action_date TEXT NOT NULL,
      entity_type TEXT NOT NULL,
      entity_id INTEGER,
      action TEXT NOT NULL,
      old_values TEXT,
      new_values TEXT,
      reason TEXT NOT NULL DEFAULT ''
    )''',
    '''CREATE TABLE number_sequences(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      doc_type TEXT NOT NULL UNIQUE,
      prefix TEXT NOT NULL,
      next_number INTEGER NOT NULL DEFAULT 1,
      padding INTEGER NOT NULL DEFAULT 5
    )''',
    '''CREATE TABLE app_backups(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      backup_date TEXT NOT NULL,
      file_path TEXT NOT NULL,
      file_size INTEGER NOT NULL DEFAULT 0,
      status TEXT NOT NULL DEFAULT 'ok',
      notes TEXT NOT NULL DEFAULT ''
    )''',
  ];

  static Future<void> seed(Database db) async {
    final now = DateTime.now().toIso8601String();
    await db.insert('settings', {
      'id': 1,
      'company_name': 'شركة فود ماستر للتجارة والتوزيع',
      'address': 'القاهرة - مصر',
      'phone': '',
      'tax_number': '',
      'currency': 'EGP',
      'tax_enabled': 0,
      'default_tax_rate': 0,
      'allow_negative_stock': 0,
      'expiry_alert_days': 30,
      'costing_method': 'MAVG',
    });
    for (final w in [
      {'code': 'WH1', 'name': 'المخزن الرئيسي', 'address': 'المقر الرئيسي', 'manager': ''},
      {'code': 'WH2', 'name': 'مخزن الفرع', 'address': 'الفرع', 'manager': ''},
    ]) {
      await db.insert('warehouses', {...w, 'is_active': 1, 'created_at': now});
    }
    for (final u in [
      {'name': 'قطعة', 'symbol': 'قطعة'},
      {'name': 'كرتونة', 'symbol': 'كرتونة'},
      {'name': 'كيلوجرام', 'symbol': 'كجم'},
      {'name': 'لتر', 'symbol': 'لتر'},
      {'name': 'علبة', 'symbol': 'علبة'},
    ]) {
      await db.insert('units', u);
    }
    for (final c in ['مواد غذائية', 'مشروبات', 'منظفات', 'أخرى']) {
      await db.insert('categories', {'name': c});
    }
    await db.insert('cash_accounts', {
      'name': 'الخزينة الرئيسية',
      'account_type': 'cash',
      'opening_balance': 0,
      'is_active': 1,
    });
    await db.insert('cash_accounts', {
      'name': 'حساب البنك',
      'account_type': 'bank',
      'opening_balance': 0,
      'is_active': 1,
    });
    for (final e in ['إيجار', 'رواتب', 'كهرباء ومياه', 'نقل وشحن', 'صيانة', 'مصروفات أخرى']) {
      await db.insert('expense_categories', {'name': e});
    }
    const seqs = {
      'SI': 'S',
      'PI': 'P',
      'SR': 'SR',
      'PR': 'PR',
      'TR': 'TR',
      'AD': 'AD',
      'QT': 'QT',
      'RC': 'RC',
      'PY': 'PY',
      'EX': 'EX',
    };
    seqs.forEach((code, prefix) {
      db.insert('number_sequences', {
        'doc_type': code,
        'prefix': prefix,
        'next_number': 1,
        'padding': 5,
      });
    });
  }

  static Future<Database> openFile(String path) => openDatabase(
    path,
    version: schemaVersion,
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    onCreate: (db, version) async {
      for (final s in statements) {
        await db.execute(s);
      }
      await seed(db);
    },
  );

  /// Opens the app database in the platform databases directory.
  static Future<Database> openApp() async {
    final dir = await getDatabasesPath();
    return openFile(p.join(dir, 'food_master.db'));
  }

  static Future<Database> openInMemory(DatabaseFactory factory) => factory.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: schemaVersion,
      singleInstance: false,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        for (final s in statements) {
          await db.execute(s);
        }
        await seed(db);
      },
    ),
  );
}
