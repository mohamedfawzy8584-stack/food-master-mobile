import 'package:sqflite/sqflite.dart';

import 'models.dart';
import 'repo.dart';

/// Cash module: accounts, receipts/payments with allocations, expenses.
extension RepoCash on Repo {
  Future<List<CashAccount>> cashAccounts({bool withBalance = true}) async {
    final rows = await db.query('cash_accounts', orderBy: 'id');
    final list = rows.map(CashAccount.fromMap).toList();
    if (!withBalance) return list;
    for (final a in list) {
      a.balance = await cashBalance(a.id!);
    }
    return list;
  }

  Future<int> cashBalance(int accountId) async {
    final rows = await db.rawQuery('''
      SELECT
        (SELECT opening_balance FROM cash_accounts WHERE id = ?) +
        COALESCE((SELECT SUM(amount) FROM payments WHERE cash_account_id = ? AND status='posted' AND direction='receipt'),0) -
        COALESCE((SELECT SUM(amount) FROM payments WHERE cash_account_id = ? AND status='posted' AND direction='payment'),0) -
        COALESCE((SELECT SUM(amount) FROM expenses WHERE cash_account_id = ? AND status='posted'),0)
        AS balance
    ''', [accountId, accountId, accountId, accountId]);
    return ((rows.first['balance'] as num?) ?? 0).round();
  }

  Future<int> totalCash() async {
    final accounts = await cashAccounts();
    return accounts.fold<int>(0, (s, a) => s + a.balance);
  }

  Future<int> saveCashAccount(CashAccount a) async {
    if (a.id == null) return db.insert('cash_accounts', a.toMap());
    await db.update('cash_accounts', a.toMap(), where: 'id = ?', whereArgs: [a.id]);
    return a.id!;
  }

  // --------------------------------------------------------------- payments
  Future<List<PaymentRecord>> payments({String? direction, int limit = 200}) async {
    final rows = await db.rawQuery('''
      SELECT pm.*, COALESCE(p.name,'') AS party_name, COALESCE(c.name,'') AS cash_account_name
      FROM payments pm
      LEFT JOIN parties p ON p.id = pm.party_id
      LEFT JOIN cash_accounts c ON c.id = pm.cash_account_id
      ${direction != null ? 'WHERE pm.direction = ?' : ''}
      ORDER BY pm.payment_date DESC, pm.id DESC LIMIT $limit
    ''', [if (direction != null) direction]);
    return rows.map(PaymentRecord.fromMap).toList();
  }

  Future<List<Map<String, Object?>>> allocationsOf(int paymentId) => db.rawQuery('''
    SELECT a.*, d.doc_no, d.grand_total, d.paid_total, d.doc_date
    FROM payment_allocations a JOIN documents d ON d.id = a.document_id
    WHERE a.payment_id = ?
  ''', [paymentId]);

  /// Open (unpaid) invoices for a party, used by the allocation picker.
  Future<List<DocumentHeader>> openInvoices(String partyType, int partyId) async {
    final type = partyType == 'customer' ? 'SI' : 'PI';
    final rows = await db.rawQuery('''
      SELECT d.*, COALESCE(p.name,'') AS party_name, COALESCE(w.name,'') AS warehouse_name
      FROM documents d
      LEFT JOIN parties p ON p.id = d.party_id
      LEFT JOIN warehouses w ON w.id = d.warehouse_id
      WHERE d.doc_type = ? AND d.party_type = ? AND d.party_id = ?
        AND d.status = 'posted' AND d.grand_total > d.paid_total
      ORDER BY d.doc_date
    ''', [type, partyType, partyId]);
    return rows.map(DocumentHeader.fromMap).toList();
  }

  Future<int> savePayment({
    int? id,
    required String direction,
    required String partyType,
    required int partyId,
    required DateTime date,
    required int cashAccountId,
    required int amount,
    String method = 'cash',
    String referenceNo = '',
    String notes = '',
    Map<int, int> allocations = const {},
    bool post = true,
  }) async {
    if (amount <= 0) throw const ValidationException('المبلغ يجب أن يكون أكبر من صفر');
    final allocated = allocations.values.fold<int>(0, (s, v) => s + v);
    if (allocated > amount) {
      throw const ValidationException('مجموع التخصيصات أكبر من قيمة السند');
    }
    return tx((t) async {
      int payId;
      final no = id == null ? await nextNo(t, direction == 'receipt' ? 'RC' : 'PY') : null;
      if (id == null) {
        payId = await t.insert('payments', {
          'payment_no': no,
          'payment_date': fmtDbDate(date),
          'direction': direction,
          'party_type': partyType,
          'party_id': partyId,
          'cash_account_id': cashAccountId,
          'method': method,
          'amount': amount,
          'reference_no': referenceNo,
          'notes': notes,
          'status': 'draft',
          'created_at': DateTime.now().toIso8601String(),
        });
      } else {
        payId = id;
        final existing = await t.query('payments', where: 'id = ?', whereArgs: [id]);
        if (existing.isEmpty) throw const ValidationException('السند غير موجود');
        if (existing.first['status'] != 'draft') {
          throw const ValidationException('لا يمكن تعديل سند مرحّل');
        }
        await t.update(
          'payments',
          {
            'payment_date': fmtDbDate(date),
            'party_type': partyType,
            'party_id': partyId,
            'cash_account_id': cashAccountId,
            'method': method,
            'amount': amount,
            'reference_no': referenceNo,
            'notes': notes,
          },
          where: 'id = ?',
          whereArgs: [payId],
        );
        await t.delete('payment_allocations', where: 'payment_id = ?', whereArgs: [payId]);
      }
      if (post) {
        await _postPayment(t, payId, allocations: allocations);
      }
      return payId;
    });
  }

  Future<void> postPayment(int id, {Map<int, int> allocations = const {}}) async {
    await tx((t) => _postPayment(t, id, allocations: allocations));
  }

  Future<void> _postPayment(Transaction t, int payId, {Map<int, int> allocations = const {}}) async {
    final rows = await t.query('payments', where: 'id = ?', whereArgs: [payId]);
    if (rows.isEmpty) throw const ValidationException('السند غير موجود');
    final p = rows.first;
    if (p['status'] != 'draft') throw const ValidationException('السند مرحّل بالفعل');
    final amount = (p['amount'] as num).toInt();
    var remaining = amount;
    for (final entry in allocations.entries) {
      if (entry.value <= 0) continue;
      final docs = await t.query('documents', where: 'id = ?', whereArgs: [entry.key]);
      if (docs.isEmpty) throw const ValidationException('الفاتورة غير موجودة');
      final doc = docs.first;
      final docRemaining = (doc['grand_total'] as num).toInt() - (doc['paid_total'] as num).toInt();
      if (entry.value > docRemaining) {
        throw ValidationException('مبلغ التخصيص أكبر من المتبقي على الفاتورة ${doc['doc_no']}');
      }
      if (entry.value > remaining) {
        throw const ValidationException('مجموع التخصيصات أكبر من قيمة السند');
      }
      await t.insert('payment_allocations', {
        'payment_id': payId,
        'document_id': entry.key,
        'allocated_amount': entry.value,
      });
      await t.update(
        'documents',
        {'paid_total': (doc['paid_total'] as num).toInt() + entry.value},
        where: 'id = ?',
        whereArgs: [entry.key],
      );
      remaining -= entry.value;
    }
    await t.update(
      'payments',
      {'status': 'posted', 'posted_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [payId],
    );
    await audit(t, 'payment', payId, 'post', newValues: '${amount / 100}');
  }

  Future<void> cancelPayment(int id) async {
    await tx((t) async {
      final rows = await t.query('payments', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) return;
      if (rows.first['status'] != 'posted') {
        await t.delete('payment_allocations', where: 'payment_id = ?', whereArgs: [id]);
        await t.delete('payments', where: 'id = ?', whereArgs: [id]);
        return;
      }
      final allocs = await t.query('payment_allocations', where: 'payment_id = ?', whereArgs: [id]);
      for (final a in allocs) {
        final docId = a['document_id'] as int;
        final value = (a['allocated_amount'] as num).toInt();
        final docs = await t.query('documents', where: 'id = ?', whereArgs: [docId]);
        if (docs.isEmpty) continue;
        final paid = (docs.first['paid_total'] as num).toInt();
        await t.update(
          'documents',
          {'paid_total': paid - value < 0 ? 0 : paid - value},
          where: 'id = ?',
          whereArgs: [docId],
        );
      }
      await t.update('payments', {'status': 'cancelled'}, where: 'id = ?', whereArgs: [id]);
      await audit(t, 'payment', id, 'cancel');
    });
  }

  // --------------------------------------------------------------- expenses
  Future<List<ExpenseRecord>> expenses({int limit = 200}) async {
    final rows = await db.rawQuery('''
      SELECT e.*, COALESCE(c.name,'') AS category_name, COALESCE(a.name,'') AS cash_account_name
      FROM expenses e
      LEFT JOIN expense_categories c ON c.id = e.category_id
      LEFT JOIN cash_accounts a ON a.id = e.cash_account_id
      ORDER BY e.expense_date DESC, e.id DESC LIMIT $limit
    ''');
    return rows.map(ExpenseRecord.fromMap).toList();
  }

  Future<List<ExpenseCategory>> expenseCategories() async {
    final rows = await db.query('expense_categories', orderBy: 'name');
    return rows
        .map((m) => ExpenseCategory(id: m['id'] as int?, name: (m['name'] as String?) ?? ''))
        .toList();
  }

  Future<int> saveExpense({
    int? id,
    required DateTime date,
    int? categoryId,
    required int cashAccountId,
    required String description,
    required int amount,
    String notes = '',
    bool post = true,
  }) async {
    if (amount <= 0) throw const ValidationException('المبلغ يجب أن يكون أكبر من صفر');
    if (description.trim().isEmpty) throw const ValidationException('وصف المصروف مطلوب');
    return tx((t) async {
      int expenseId;
      if (id == null) {
        final no = await nextNo(t, 'EX');
        expenseId = await t.insert('expenses', {
          'expense_no': no,
          'expense_date': fmtDbDate(date),
          'category_id': categoryId,
          'cash_account_id': cashAccountId,
          'description': description,
          'amount': amount,
          'notes': notes,
          'status': 'draft',
          'created_at': DateTime.now().toIso8601String(),
        });
      } else {
        expenseId = id;
        await t.update(
          'expenses',
          {
            'expense_date': fmtDbDate(date),
            'category_id': categoryId,
            'cash_account_id': cashAccountId,
            'description': description,
            'amount': amount,
            'notes': notes,
          },
          where: 'id = ?',
          whereArgs: [expenseId],
        );
      }
      if (post) {
        await t.update(
          'expenses',
          {'status': 'posted', 'posted_at': DateTime.now().toIso8601String()},
          where: 'id = ?',
          whereArgs: [expenseId],
        );
        await audit(t, 'expense', expenseId, 'post', newValues: description);
      }
      return expenseId;
    });
  }

  Future<void> cancelExpense(int id) async {
    await db.update('expenses', {'status': 'cancelled'}, where: 'id = ?', whereArgs: [id]);
    await audit(db, 'expense', id, 'cancel');
  }
}

class ExpenseCategory {
  final int? id;
  final String name;
  ExpenseCategory({this.id, required this.name});
}
