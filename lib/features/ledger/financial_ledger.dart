part of 'ledger.dart';

enum DebtDirection { borrowed, lent }

typedef ExpensePart = ({String category, int amount});

String financialDay(DateTime date) => DateTime(
  date.year,
  date.month,
  date.day,
).toIso8601String().split('T').first;

extension FinancialLedger on Ledger {
  Future<void> _createFinance(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE refunds (
      id INTEGER PRIMARY KEY, original INTEGER NOT NULL REFERENCES entries(id),
      amount INTEGER NOT NULL CHECK(amount > 0), occurred INTEGER NOT NULL
    )''');
    await db.execute('CREATE INDEX refunds_original ON refunds(original)');
    await db.execute('CREATE INDEX refunds_date ON refunds(occurred)');
    await db.execute('''CREATE TABLE debts (
      id INTEGER PRIMARY KEY, title TEXT NOT NULL, direction TEXT NOT NULL CHECK(direction IN ('borrowed','lent')),
      wallet INTEGER NOT NULL REFERENCES wallets(id), principal INTEGER NOT NULL CHECK(principal > 0), occurred INTEGER NOT NULL
    )''');
    await db.execute('''CREATE TABLE debt_repayments (
      id INTEGER PRIMARY KEY, debt INTEGER NOT NULL REFERENCES debts(id), wallet INTEGER NOT NULL REFERENCES wallets(id),
      amount INTEGER NOT NULL CHECK(amount > 0), occurred INTEGER NOT NULL
    )''');
    await db.execute('CREATE INDEX debts_wallet ON debts(wallet)');
    await db.execute('CREATE INDEX repayments_debt ON debt_repayments(debt)');
    await db.execute(
      'CREATE INDEX repayments_wallet ON debt_repayments(wallet)',
    );
    await db.execute('''CREATE TABLE bills (
      id INTEGER PRIMARY KEY, title TEXT NOT NULL, amount INTEGER NOT NULL CHECK(amount > 0),
      wallet INTEGER NOT NULL REFERENCES wallets(id), category TEXT NOT NULL,
      first_due TEXT NOT NULL, next_due TEXT NOT NULL, ordinal INTEGER NOT NULL DEFAULT 0,
      frequency TEXT NOT NULL CHECK(frequency IN ('once','weekly','monthly')),
      subscription INTEGER NOT NULL DEFAULT 0, active INTEGER NOT NULL DEFAULT 1
    )''');
    await db.execute('CREATE INDEX bills_due ON bills(active, next_due)');
    await db.execute('''CREATE TABLE bill_payments (
      bill INTEGER NOT NULL REFERENCES bills(id), due TEXT NOT NULL,
      entry INTEGER NOT NULL UNIQUE REFERENCES entries(id), PRIMARY KEY(bill, due)
    )''');
    await db.execute(
      '''CREATE VIEW money_activity (kind, wallet, category, amount, occurred, wallet_delta) AS
      SELECT kind, wallet, category, amount, occurred,
        CASE WHEN kind = 'income' THEN amount ELSE -amount END FROM entries
      UNION ALL SELECT 'expense', e.wallet, e.category, -r.amount, r.occurred, r.amount
        FROM refunds r JOIN entries e ON e.id = r.original
      UNION ALL SELECT 'debt', wallet, '', principal, occurred,
        CASE WHEN direction = 'borrowed' THEN principal ELSE -principal END FROM debts
      UNION ALL SELECT 'debt', r.wallet, '', r.amount, r.occurred,
        CASE WHEN d.direction = 'borrowed' THEN -r.amount ELSE r.amount END
        FROM debt_repayments r JOIN debts d ON d.id = r.debt''',
    );
  }

  Future<void> recordRefund(int original, int amount, DateTime date) async {
    _requireAmount(amount);
    await (await _database).transaction((tx) async {
      final matches = await tx.rawQuery(
        '''SELECT e.amount, e.occurred,
        COALESCE((SELECT SUM(r.amount) FROM refunds r WHERE r.original = e.id), 0) AS refunded
        FROM entries e WHERE e.id = ? AND e.kind = 'expense' ''',
        [original],
      );
      final entry = matches.singleOrNull;
      final time = date.millisecondsSinceEpoch;
      if (entry == null ||
          time < (entry['occurred'] as int) ||
          amount > (entry['amount'] as int) - (entry['refunded'] as int)) {
        throw StateError(
          'Refund exceeds the available expense amount or predates it',
        );
      }
      await tx.insert('refunds', {
        'original': original,
        'amount': amount,
        'occurred': time,
      });
    });
  }

  Future<List<LedgerRow>> refundHistory(int original) async =>
      (await _database).query(
        'refunds',
        where: 'original = ?',
        whereArgs: [original],
        orderBy: 'occurred DESC, id DESC',
      );

  Future<void> createDebt({
    required String title,
    required DebtDirection direction,
    required int wallet,
    required int principal,
    required DateTime date,
  }) async {
    _requireAmount(principal);
    await (await _database).insert('debts', {
      'title': _financeTitle(title),
      'direction': direction.name,
      'wallet': wallet,
      'principal': principal,
      'occurred': date.millisecondsSinceEpoch,
    });
  }

  Future<List<LedgerRow>> debtsWithBalances() async =>
      (await _database).rawQuery('''SELECT d.*,
    d.principal - COALESCE((SELECT SUM(r.amount) FROM debt_repayments r WHERE r.debt = d.id), 0) AS outstanding
    FROM debts d ORDER BY outstanding = 0, d.id DESC''');

  Future<List<LedgerRow>> debtRepayments(int debt) async =>
      (await _database).query(
        'debt_repayments',
        where: 'debt = ?',
        whereArgs: [debt],
        orderBy: 'occurred DESC, id DESC',
      );

  Future<void> repayDebt(
    int debt,
    int wallet,
    int amount,
    DateTime date,
  ) async {
    _requireAmount(amount);
    await (await _database).transaction((tx) async {
      final matches = await tx.rawQuery(
        '''SELECT d.occurred, d.principal -
        COALESCE((SELECT SUM(r.amount) FROM debt_repayments r WHERE r.debt = d.id), 0) AS outstanding
        FROM debts d WHERE d.id = ?''',
        [debt],
      );
      final row = matches.singleOrNull;
      final time = date.millisecondsSinceEpoch;
      if (row == null ||
          amount > (row['outstanding'] as int) ||
          time < (row['occurred'] as int)) {
        throw StateError(
          'Repayment exceeds outstanding principal or predates the debt',
        );
      }
      await tx.insert('debt_repayments', {
        'debt': debt,
        'wallet': wallet,
        'amount': amount,
        'occurred': time,
      });
    });
  }

  Future<void> saveSplitExpense({
    required int wallet,
    required int total,
    required List<ExpensePart> parts,
    required DateTime date,
    required String note,
  }) async {
    _requireAmount(total);
    if (parts.length < 2 ||
        parts.length > 20 ||
        parts.any(
          (part) =>
              part.amount <= 0 ||
              part.amount > maxMinor ||
              part.category.trim().isEmpty,
        ) ||
        parts.fold(0, (sum, part) => sum + part.amount) != total) {
      throw ArgumentError('Split lines must add up to the expense total');
    }
    await (await _database).transaction((tx) async {
      final batch = tx.batch();
      for (final part in parts) {
        batch.insert('entries', {
          'kind': 'expense',
          'wallet': wallet,
          'amount': part.amount,
          'category': part.category,
          'note': note.trim().isEmpty
              ? 'Split expense'
              : 'Split expense: ${note.trim()}',
          'occurred': date.millisecondsSinceEpoch,
        });
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> createBill({
    required String title,
    required int amount,
    required int wallet,
    required String category,
    required DateTime due,
    RepeatInterval? repeat,
    bool subscription = false,
  }) async {
    _requireAmount(amount);
    if (category.trim().isEmpty || (subscription && repeat == null)) {
      throw ArgumentError('Invalid bill');
    }
    final day = financialDay(due);
    await (await _database).insert('bills', {
      'title': _financeTitle(title),
      'amount': amount,
      'wallet': wallet,
      'category': category,
      'first_due': day,
      'next_due': day,
      'frequency': repeat?.name ?? 'once',
      'subscription': subscription ? 1 : 0,
    });
  }

  Future<List<LedgerRow>> bills() async =>
      (await _database).query('bills', orderBy: 'active DESC, next_due, id');

  Future<void> stopBill(int id) async {
    await (await _database).update(
      'bills',
      {'active': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> payBill(int id, String expectedDue, DateTime paid) async {
    await (await _database).transaction((tx) async {
      final bills = await tx.query(
        'bills',
        where: 'id = ? AND active = 1 AND next_due = ?',
        whereArgs: [id, expectedDue],
      );
      final bill = bills.singleOrNull;
      if (bill == null || financialDay(paid).compareTo(expectedDue) < 0) {
        throw StateError('Payment is stale or early');
      }
      final entry = await tx.insert('entries', {
        'wallet': bill['wallet'],
        'kind': 'expense',
        'amount': bill['amount'],
        'category': bill['category'],
        'note': bill['title'],
        'occurred': paid.millisecondsSinceEpoch,
      });
      await tx.insert('bill_payments', {
        'bill': id,
        'due': expectedDue,
        'entry': entry,
      });
      final frequency = bill['frequency'] as String;
      final ordinal = (bill['ordinal'] as int) + 1;
      final next = frequency == 'once'
          ? {'active': 0}
          : {
              'ordinal': ordinal,
              'next_due': financialDay(
                recurringDate(
                  DateTime.parse(bill['first_due'] as String),
                  RepeatInterval.values.byName(frequency),
                  ordinal,
                ),
              ),
            };
      await tx.update('bills', next, where: 'id = ?', whereArgs: [id]);
    });
  }
}

void _requireAmount(int amount) {
  if (amount <= 0 || amount > maxMinor) throw ArgumentError('Invalid amount');
}

String _financeTitle(String input) {
  final title = input.trim();
  if (title.isEmpty || title.length > 80) throw ArgumentError('Invalid name');
  return title;
}
