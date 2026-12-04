part of 'ledger.dart';

const _extensionTables = [
  'archived_categories',
  'debt_interest_terms',
  'debt_interest_payments',
  'shared_expense_shares',
  'shared_expense_receipts',
  'financial_reversals',
];

String _activeFinance(String kind, String row) =>
    "NOT EXISTS (SELECT 1 FROM financial_reversals x WHERE x.kind = '$kind' AND x.record = $row.id)";

extension FinancialExtensions on Ledger {
  Future<void> _createFinancialExtensions(DatabaseExecutor db) async {
    await db.execute(
      '''CREATE TABLE archived_categories (
      kind TEXT NOT NULL, name TEXT NOT NULL COLLATE NOCASE,
      PRIMARY KEY(kind, name), FOREIGN KEY(kind, name)
      REFERENCES custom_categories(kind, name) ON UPDATE CASCADE ON DELETE CASCADE)''',
    );
    await db.execute('''CREATE TABLE debt_interest_terms (
      debt INTEGER PRIMARY KEY REFERENCES debts(id),
      amount INTEGER NOT NULL CHECK(amount > 0))''');
    await db.execute('''CREATE TABLE debt_interest_payments (
      id INTEGER PRIMARY KEY, debt INTEGER NOT NULL REFERENCES debts(id),
      wallet INTEGER NOT NULL REFERENCES wallets(id), amount INTEGER NOT NULL CHECK(amount > 0),
      occurred INTEGER NOT NULL)''');
    await db.execute(
      'CREATE INDEX interest_debt ON debt_interest_payments(debt)',
    );
    await db.execute('''CREATE TABLE shared_expense_shares (
      id INTEGER PRIMARY KEY, original INTEGER NOT NULL REFERENCES entries(id),
      person TEXT NOT NULL COLLATE NOCASE, amount INTEGER NOT NULL CHECK(amount > 0),
      UNIQUE(original, person))''');
    await db.execute('''CREATE TABLE shared_expense_receipts (
      id INTEGER PRIMARY KEY, share INTEGER NOT NULL REFERENCES shared_expense_shares(id),
      wallet INTEGER NOT NULL REFERENCES wallets(id), amount INTEGER NOT NULL CHECK(amount > 0),
      occurred INTEGER NOT NULL)''');
    await db.execute(
      'CREATE INDEX shared_receipt_share ON shared_expense_receipts(share)',
    );
    await db.execute(
      '''CREATE TABLE financial_reversals (
      kind TEXT NOT NULL CHECK(kind IN ('refund','principal','interest','settlement')),
      record INTEGER NOT NULL, reversed_at INTEGER NOT NULL, PRIMARY KEY(kind, record))''',
    );
    await db.execute('DROP VIEW money_activity');
    await db.execute(
      '''CREATE VIEW money_activity (kind, wallet, category, amount, occurred, wallet_delta) AS
      SELECT kind, wallet, category, amount, occurred, CASE WHEN kind = 'income' THEN amount ELSE -amount END FROM entries
      UNION ALL SELECT 'expense', e.wallet, e.category, -r.amount, r.occurred, r.amount
        FROM refunds r JOIN entries e ON e.id = r.original WHERE ${_activeFinance('refund', 'r')}
      UNION ALL SELECT 'debt', wallet, '', principal, occurred,
        CASE WHEN direction = 'borrowed' THEN principal ELSE -principal END FROM debts
      UNION ALL SELECT 'debt', r.wallet, '', r.amount, r.occurred,
        CASE WHEN d.direction = 'borrowed' THEN -r.amount ELSE r.amount END
        FROM debt_repayments r JOIN debts d ON d.id = r.debt WHERE ${_activeFinance('principal', 'r')}
      UNION ALL SELECT CASE WHEN d.direction = 'borrowed' THEN 'expense' ELSE 'income' END,
        r.wallet, 'Debt interest', r.amount, r.occurred,
        CASE WHEN d.direction = 'borrowed' THEN -r.amount ELSE r.amount END
        FROM debt_interest_payments r JOIN debts d ON d.id = r.debt WHERE ${_activeFinance('interest', 'r')}
      UNION ALL SELECT 'expense', r.wallet, e.category, -r.amount, r.occurred, r.amount
        FROM shared_expense_receipts r JOIN shared_expense_shares s ON s.id = r.share
        JOIN entries e ON e.id = s.original WHERE ${_activeFinance('settlement', 'r')}''',
    );
  }

  Future<void> renameCategory(
    EntryKind kind,
    String oldName,
    String newLabel,
  ) async {
    final label = newLabel.trim();
    if (kind == EntryKind.transfer ||
        label.isEmpty ||
        label.length > 60 ||
        label.contains('/')) {
      throw ArgumentError('Invalid category name');
    }
    final parent = oldName.contains(' / ') ? oldName.split(' / ').first : null;
    final name = parent == null ? label : '$parent / $label';
    final builtIn = kind == EntryKind.income
        ? incomeCategories
        : expenseCategories;
    await (await _database).transaction((tx) async {
      final rows = await tx.query(
        'custom_categories',
        where: 'kind = ?',
        whereArgs: [kind.name],
      );
      if (!rows.any((row) => row['name'] == oldName)) {
        throw StateError('Category changed');
      }
      final changes = <String, String>{
        oldName: name,
        if (parent == null)
          for (final row in rows)
            if ((row['name'] as String).startsWith('$oldName / '))
              row['name'] as String:
                  name + (row['name'] as String).substring(oldName.length),
      };
      final reserved = {
        ...builtIn.map((item) => item.toLowerCase()),
        for (final row in rows)
          if (!changes.containsKey(row['name']))
            (row['name'] as String).toLowerCase(),
      };
      if (changes.values.any((to) => reserved.contains(to.toLowerCase()))) {
        throw StateError('Category exists');
      }
      for (final change in changes.entries) {
        final from = change.key;
        final to = change.value;
        await tx.update(
          'custom_categories',
          {'name': to},
          where: 'kind = ? AND name = ?',
          whereArgs: [kind.name, from],
        );
        for (final table in ['entries', 'recurring_rules']) {
          await tx.update(
            table,
            {'category': to},
            where: 'kind = ? AND category = ?',
            whereArgs: [kind.name, from],
          );
        }
        if (kind == EntryKind.expense) {
          for (final table in ['budgets', 'bills']) {
            await tx.update(
              table,
              {'category': to},
              where: 'category = ?',
              whereArgs: [from],
            );
          }
        }
      }
    });
  }

  Future<void> archiveCategory(
    EntryKind kind,
    String name,
    bool archived,
  ) async {
    await (await _database).transaction((tx) async {
      final rows = await tx.query(
        'custom_categories',
        where: 'kind = ?',
        whereArgs: [kind.name],
      );
      if (!rows.any((row) => row['name'] == name)) {
        throw StateError('Category changed');
      }
      if (!archived && name.contains(' / ')) {
        final parent = name.split(' / ').first;
        final hidden = await tx.query(
          'archived_categories',
          where: 'kind = ? AND name = ?',
          whereArgs: [kind.name, parent],
        );
        if (hidden.isNotEmpty) throw StateError('Unarchive the parent first');
      }
      for (final row in rows) {
        final path = row['name'] as String;
        if (path != name && (!archived || !path.startsWith('$name / '))) {
          continue;
        }
        if (archived) {
          await tx.insert('archived_categories', {
            'kind': kind.name,
            'name': path,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        } else {
          await tx.delete(
            'archived_categories',
            where: 'kind = ? AND name = ?',
            whereArgs: [kind.name, path],
          );
        }
      }
    });
  }

  Future<void> reverseFinancialRecord(String kind, int id) async {
    final table = switch (kind) {
      'refund' => 'refunds',
      'principal' => 'debt_repayments',
      'interest' => 'debt_interest_payments',
      'settlement' => 'shared_expense_receipts',
      _ => throw ArgumentError('Invalid record type'),
    };
    await (await _database).transaction((tx) async {
      final rows = await tx.query(table, where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) throw StateError('Record missing');
      await tx.insert('financial_reversals', {
        'kind': kind,
        'record': id,
        'reversed_at': DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    });
  }

  Future<List<LedgerRow>> expenseShares(int expense) async =>
      (await _database).rawQuery(
        '''SELECT s.*,
      COALESCE((SELECT SUM(r.amount) FROM shared_expense_receipts r
        WHERE r.share = s.id AND ${_activeFinance('settlement', 'r')}), 0) AS received
      FROM shared_expense_shares s WHERE s.original = ? ORDER BY s.person''',
        [expense],
      );

  Future<List<LedgerRow>> shareReceipts(int share) async =>
      (await _database).rawQuery(
        '''SELECT r.*, x.reversed_at FROM shared_expense_receipts r
      LEFT JOIN financial_reversals x ON x.kind = 'settlement' AND x.record = r.id
      WHERE r.share = ? ORDER BY r.occurred DESC, r.id DESC''',
        [share],
      );

  Future<void> addExpenseShare(int expense, String person, int amount) async {
    _requireAmount(amount);
    await (await _database).transaction((tx) async {
      final rows = await tx.rawQuery(
        '''SELECT e.amount -
      COALESCE((SELECT SUM(s.amount) FROM shared_expense_shares s WHERE s.original = e.id), 0) -
      COALESCE((SELECT SUM(r.amount) FROM refunds r WHERE r.original = e.id
        AND ${_activeFinance('refund', 'r')}), 0) AS available
      FROM entries e WHERE e.id = ? AND e.kind = 'expense' ''',
        [expense],
      );
      final available = rows.singleOrNull?['available'] as int?;
      if (available == null || amount > available) {
        throw StateError('Share exceeds the available expense amount');
      }
      await tx.insert('shared_expense_shares', {
        'original': expense,
        'person': _financeTitle(person),
        'amount': amount,
      });
    });
  }

  Future<void> settleExpenseShare(
    int share,
    int wallet,
    int amount,
    DateTime date,
  ) async {
    _requireAmount(amount);
    await (await _database).transaction((tx) async {
      final rows = await tx.rawQuery(
        '''SELECT e.occurred, s.amount -
      COALESCE((SELECT SUM(r.amount) FROM shared_expense_receipts r WHERE r.share = s.id
        AND ${_activeFinance('settlement', 'r')}), 0) AS available
      FROM shared_expense_shares s JOIN entries e ON e.id = s.original WHERE s.id = ?''',
        [share],
      );
      final row = rows.singleOrNull;
      final time = date.millisecondsSinceEpoch;
      if (row == null ||
          amount > (row['available'] as int) ||
          time < (row['occurred'] as int)) {
        throw StateError(
          'Settlement exceeds the share or predates the expense',
        );
      }
      await tx.insert('shared_expense_receipts', {
        'share': share,
        'wallet': wallet,
        'amount': amount,
        'occurred': time,
      });
    });
  }
}
