part of 'ledger.dart';

const _extensionTables = [
  'archived_categories',
  'debt_interest_terms',
  'debt_interest_payments',
  'shared_expense_shares',
  'shared_expense_receipts',
  'financial_reversals',
];

const _v8Tables = [
  'entry_reversals',
  'split_groups',
  'split_group_entries',
  'savings_goal_meta',
  'bill_payment_archive',
];

const _v9Tables = [
  'planner_tasks',
  'expense_templates',
  'notification_entries',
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
  }

  Future<void> _createV8Extensions(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE entry_reversals (
      entry INTEGER PRIMARY KEY REFERENCES entries(id) ON DELETE CASCADE,
      reversed_at INTEGER NOT NULL)''');
    await db.execute(
      '''CREATE TABLE split_groups (
      id INTEGER PRIMARY KEY, note TEXT NOT NULL, occurred INTEGER NOT NULL)''',
    );
    await db.execute(
      '''CREATE TABLE split_group_entries (
      entry INTEGER PRIMARY KEY REFERENCES entries(id) ON DELETE CASCADE,
      split_group INTEGER NOT NULL REFERENCES split_groups(id) ON DELETE CASCADE)''',
    );
    await db.execute(
      'CREATE INDEX split_group_entries_group ON split_group_entries(split_group)',
    );
    await db.execute('''CREATE TABLE savings_goal_meta (
      goal INTEGER PRIMARY KEY REFERENCES savings_goals(id) ON DELETE CASCADE,
      target_date TEXT,
      wallet INTEGER REFERENCES wallets(id) ON DELETE SET NULL)''');
    await db.execute('''CREATE TABLE bill_payment_archive (
      entry INTEGER PRIMARY KEY REFERENCES entries(id),
      bill INTEGER NOT NULL REFERENCES bills(id), due TEXT NOT NULL)''');
    await db.execute(
      'CREATE INDEX bill_payment_archive_bill ON bill_payment_archive(bill)',
    );
    await db.execute('DROP VIEW money_activity');
    await db.execute(
      '''CREATE VIEW money_activity (kind, wallet, category, amount, occurred, wallet_delta) AS
      SELECT kind, wallet, category, amount, occurred, CASE WHEN kind = 'income' THEN amount ELSE -amount END
        FROM entries e WHERE NOT EXISTS (SELECT 1 FROM entry_reversals x WHERE x.entry = e.id)
      UNION ALL SELECT 'expense', e.wallet, e.category, -r.amount, r.occurred, r.amount
        FROM refunds r JOIN entries e ON e.id = r.original
        WHERE ${_activeFinance('refund', 'r')} AND NOT EXISTS (SELECT 1 FROM entry_reversals x WHERE x.entry = e.id)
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
        JOIN entries e ON e.id = s.original
        WHERE ${_activeFinance('settlement', 'r')} AND NOT EXISTS (SELECT 1 FROM entry_reversals x WHERE x.entry = e.id)''',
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

  Future<List<LedgerRow>> billPaymentHistory(int billId) async =>
      (await _database).rawQuery(
        '''SELECT * FROM (
        SELECT p.bill, p.due, p.entry AS entry, e.amount, e.occurred, x.reversed_at
        FROM bill_payments p
        JOIN entries e ON e.id = p.entry
        LEFT JOIN entry_reversals x ON x.entry = p.entry
        WHERE p.bill = ?
        UNION ALL SELECT p.bill, p.due, p.entry, e.amount, e.occurred, x.reversed_at
        FROM bill_payment_archive p JOIN entries e ON e.id = p.entry
        JOIN entry_reversals x ON x.entry = p.entry WHERE p.bill = ?
        ) ORDER BY due DESC, entry DESC''',
        [billId, billId],
      );

  Future<void> reverseBillPayment(int entryId) async {
    await (await _database).transaction((tx) async {
      final reversals = await tx.query(
        'entry_reversals',
        where: 'entry = ?',
        whereArgs: [entryId],
      );
      if (reversals.isNotEmpty) return;
      final rows = await tx.rawQuery(
        '''SELECT p.bill, p.due, b.first_due, b.frequency, b.ordinal, b.active
        FROM bill_payments p JOIN bills b ON b.id = p.bill WHERE p.entry = ?''',
        [entryId],
      );
      final payment = rows.singleOrNull;
      if (payment == null) throw StateError('Bill payment missing');
      await _assertEntryReversible(tx, entryId);
      await tx.insert('entry_reversals', {
        'entry': entryId,
        'reversed_at': DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      final frequency = payment['frequency'] as String;
      final ordinal = payment['ordinal'] as int;
      if (frequency == 'once' && payment['active'] == 0) {
        await tx.update(
          'bills',
          {'active': 1},
          where: 'id = ?',
          whereArgs: [payment['bill']],
        );
      } else if (frequency != 'once' && ordinal > 0) {
        final prevOrdinal = ordinal - 1;
        final prevDue = financialDay(
          recurringDate(
            DateTime.parse(payment['first_due'] as String),
            RepeatInterval.values.byName(frequency),
            prevOrdinal,
          ),
        );
        if (prevDue == payment['due'] && payment['active'] == 1) {
          await tx.update(
            'bills',
            {'ordinal': prevOrdinal, 'next_due': prevDue, 'active': 1},
            where: 'id = ?',
            whereArgs: [payment['bill']],
          );
        } else {
          throw StateError(
            'Only the latest payment of an active schedule can be reversed',
          );
        }
      } else {
        throw StateError('Payment schedule cannot be reopened');
      }
    });
  }

  Future<void> reverseSplitEntry(int entryId) async {
    await (await _database).transaction((tx) async {
      final rows = await tx.rawQuery(
        '''SELECT e.kind, e.note, g.split_group
        FROM entries e LEFT JOIN split_group_entries g ON g.entry = e.id
        WHERE e.id = ? AND NOT EXISTS (SELECT 1 FROM bill_payments p WHERE p.entry = e.id)
          AND NOT EXISTS (SELECT 1 FROM bill_payment_archive a WHERE a.entry = e.id)''',
        [entryId],
      );
      final row = rows.singleOrNull;
      if (row == null || row['kind'] != 'expense') {
        throw StateError('Split entry missing');
      }
      final note = row['note'] as String;
      final isSplit =
          row['split_group'] != null ||
          note == 'Split expense' ||
          note.startsWith('Split expense: ');
      if (!isSplit) throw StateError('Not a split expense');
      await _assertEntryReversible(tx, entryId);
      await tx.insert('entry_reversals', {
        'entry': entryId,
        'reversed_at': DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    });
  }

  Future<void> reverseSplitGroup(int groupId) async {
    await (await _database).transaction((tx) async {
      final rows = await tx.query(
        'split_group_entries',
        columns: ['entry'],
        where: 'split_group = ?',
        whereArgs: [groupId],
      );
      if (rows.isEmpty) throw StateError('Split group missing');
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final row in rows) {
        final entryId = row['entry'] as int;
        await _assertEntryReversible(tx, entryId);
        await tx.insert('entry_reversals', {
          'entry': entryId,
          'reversed_at': now,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
  }

  Future<
    ({
      int? reversedAt,
      bool isBillPayment,
      int? splitGroupId,
      bool isSplitExpense,
    })
  >
  entryReversalInfo(int entryId) async {
    final rows = await (await _database).rawQuery(
      '''SELECT x.reversed_at, e.kind, e.note,
      (EXISTS (SELECT 1 FROM bill_payments p WHERE p.entry = e.id)
        OR EXISTS (SELECT 1 FROM bill_payment_archive a WHERE a.entry = e.id)) AS is_bill,
      g.split_group
      FROM entries e
      LEFT JOIN entry_reversals x ON x.entry = e.id
      LEFT JOIN split_group_entries g ON g.entry = e.id
      WHERE e.id = ?''',
      [entryId],
    );
    final row = rows.singleOrNull;
    if (row == null) {
      return (
        reversedAt: null,
        isBillPayment: false,
        splitGroupId: null,
        isSplitExpense: false,
      );
    }
    final note = row['note'] as String;
    final splitGroupId = row['split_group'] as int?;
    final isSplit =
        row['kind'] == 'expense' &&
        (splitGroupId != null ||
            note == 'Split expense' ||
            note.startsWith('Split expense: '));
    return (
      reversedAt: row['reversed_at'] as int?,
      isBillPayment: row['is_bill'] == 1,
      splitGroupId: splitGroupId,
      isSplitExpense: isSplit,
    );
  }

  Future<void> _assertEntryReversible(Transaction tx, int entryId) async {
    final links = await tx.rawQuery(
      '''SELECT 1 FROM refunds WHERE original = ? AND ${_activeFinance('refund', 'refunds')}
      UNION ALL SELECT 1 FROM shared_expense_shares WHERE original = ? LIMIT 1''',
      [entryId, entryId],
    );
    if (links.isNotEmpty) {
      throw StateError('Reverse linked refunds or shared splits first');
    }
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
      FROM entries e WHERE e.id = ? AND e.kind = 'expense'
        AND NOT EXISTS (SELECT 1 FROM entry_reversals x WHERE x.entry = e.id)''',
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

  Future<void> _createV9Extensions(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE planner_tasks (
      id INTEGER PRIMARY KEY,
      title TEXT NOT NULL,
      due_day TEXT NOT NULL,
      done INTEGER NOT NULL DEFAULT 0 CHECK(done IN (0,1)),
      created_at INTEGER NOT NULL)''');
    await db.execute('''CREATE TABLE expense_templates (
      id INTEGER PRIMARY KEY,
      title TEXT NOT NULL,
      wallet INTEGER NOT NULL REFERENCES wallets(id) ON DELETE CASCADE,
      category TEXT NOT NULL,
      amount INTEGER NOT NULL CHECK(amount > 0),
      note TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE notification_entries (
      occurrence_key TEXT PRIMARY KEY,
      entry_id INTEGER REFERENCES entries(id) ON DELETE CASCADE,
      kind TEXT NOT NULL,
      created_at INTEGER NOT NULL)''');
  }

  Future<List<LedgerRow>> plannerTasks() async => (await _database).query(
    'planner_tasks',
    orderBy: 'done, due_day, id DESC',
  );

  Future<void> savePlannerTask({
    int? id,
    required String title,
    required String dueDay,
  }) async {
    final clean = title.trim();
    if (clean.isEmpty ||
        clean.length > 100 ||
        DateTime.tryParse(dueDay) == null) {
      throw ArgumentError('Invalid planner task');
    }
    if (id == null) {
      await (await _database).insert('planner_tasks', {
        'title': clean,
        'due_day': dueDay,
        'done': 0,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
    } else {
      await (await _database).update(
        'planner_tasks',
        {'title': clean, 'due_day': dueDay},
        where: 'id = ?',
        whereArgs: [id],
      );
    }
  }

  Future<void> togglePlannerTask(int id, bool done) async {
    await (await _database).update(
      'planner_tasks',
      {'done': done ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deletePlannerTask(int id) async {
    await (await _database).delete(
      'planner_tasks',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<LedgerRow>> expenseTemplates() async =>
      (await _database).rawQuery('''
        SELECT t.*, w.name AS wallet_name
        FROM expense_templates t
        JOIN wallets w ON w.id = t.wallet
        ORDER BY t.id DESC
      ''');

  Future<void> saveExpenseTemplate({
    int? id,
    required String title,
    required int wallet,
    required String category,
    required int amount,
    required String note,
  }) async {
    final clean = _financeTitle(title);
    _requireAmount(amount);
    if (category.trim().isEmpty) throw ArgumentError('Invalid category');
    final values = {
      'title': clean,
      'wallet': wallet,
      'category': category.trim(),
      'amount': amount,
      'note': note.trim(),
    };
    if (id == null) {
      await (await _database).insert('expense_templates', values);
    } else {
      await (await _database).update(
        'expense_templates',
        values,
        where: 'id = ?',
        whereArgs: [id],
      );
    }
  }

  Future<void> deleteExpenseTemplate(int id) async {
    await (await _database).delete(
      'expense_templates',
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
