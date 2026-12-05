import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../budgets/budget.dart';
import '../reminders/reminder_bridge.dart';
import 'money.dart';

part 'financial_ledger.dart';
part 'financial_extensions.dart';
part 'ledger_backup.dart';

enum EntryKind { income, expense, transfer }

typedef LedgerRow = Map<String, Object?>;
typedef EntryCursor = ({int occurred, int id});

const entryPageSize = 30;
const trackedMeals = [
  'Food and Drinks / Breakfast',
  'Food and Drinks / Lunch',
  'Food and Drinks / Dinner',
];

const expenseCategories = [
  'Food and Drinks',
  'Food and Drinks / Breakfast',
  'Food and Drinks / Lunch',
  'Food and Drinks / Dinner',
  'Food and Drinks / Snacks',
  'Food and Drinks / Tea and Drinks',
  'Transport',
  'Transport / Bus',
  'Transport / Train',
  'Transport / Taxi',
  'Transport / Fuel',
  'Transport / Parking',
  'Education',
  'Education / Course Fees',
  'Education / Books',
  'Education / Printing',
  'Education / Stationery',
  'Education / Exam Fees',
  'Mobile and Internet',
  'Accommodation',
  'Shopping',
  'Health',
  'Entertainment',
  'Bills',
  'Family and Friends',
  'Loans and Debts',
  'Other Expenses',
];
const incomeCategories = [
  'Salary',
  'Family Allowance',
  'Scholarship',
  'Freelancing',
  'Business',
  'Gifts',
  'Other Income',
];

final ledgerProvider = Provider((ref) {
  final store = Ledger();
  ref.onDispose(store.dispose);
  return store;
});

final snapshotProvider = FutureProvider((ref) async {
  final ledger = ref.watch(ledgerProvider);
  final now = DateTime.now();
  await ledger.postRecurring(now);
  await syncBudgetAlerts(ledger, now);
  return ledger.snapshot();
});

Future<void> syncBudgetAlerts(Ledger ledger, DateTime now) async {
  if (!Platform.isAndroid) return;
  try {
    if (await reminderChannel.invokeMethod<bool>('budgetAlertsEnabled') !=
        true) {
      return;
    }
    final alerts = <String, Object>{};
    for (final usage in await ledger.budgets(now)) {
      if (!usage.nearLimit) continue;
      final key = usage.period.name;
      final level = usage.reached ? 2 : 1;
      if ((alerts[key] as int? ?? 0) < level) alerts[key] = level;
    }
    if (alerts.isEmpty) return;
    await reminderChannel.invokeMethod<void>('budgetAlerts', {
      for (final period in BudgetPeriod.values)
        if (alerts.containsKey(period.name))
          period.name: {
            'level': alerts[period.name],
            'start': financialDay(budgetWindow(period, now).start),
          },
    });
  } on PlatformException {
    // Notification failures must not block the ledger.
  } on MissingPluginException {
    // Notification support is optional on non-release hosts.
  }
}

enum RepeatInterval { weekly, monthly }

DateTime recurringDate(DateTime first, RepeatInterval interval, int ordinal) {
  if (interval == RepeatInterval.weekly) {
    return DateTime(first.year, first.month, first.day + 7 * ordinal);
  }
  final month = first.month + ordinal;
  final last = DateTime(first.year, month + 1, 0).day;
  return DateTime(first.year, month, first.day <= last ? first.day : last);
}

class Ledger {
  Ledger({DatabaseFactory? factory, String? path})
    : _factory = factory ?? databaseFactory,
      _path = path;

  final DatabaseFactory _factory;
  final String? _path;
  late final Future<Database> _database = _open();
  bool _opened = false;

  Future<Database> _open() async {
    _opened = true;
    final path = _path ?? '${await _factory.getDatabasesPath()}/moneytrack.db';
    return _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 9,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onUpgrade: (db, from, to) async {
          if (from < 2) await _createBudgets(db);
          if (from < 3) await _createSavings(db);
          if (from < 4) await _createOrganization(db);
          if (from < 5) await _createFinance(db);
          if (from < 6) await _createBackupTables(db);
          if (from < 7) await _createFinancialExtensions(db);
          if (from < 8) await _createV8Extensions(db);
          if (from < 9) await _createV9Extensions(db);
        },
        onCreate: (db, version) async {
          await db.execute(
            '''CREATE TABLE wallets (
          id INTEGER PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE UNIQUE,
          type TEXT NOT NULL CHECK(type IN ('Cash','Bank')), opening INTEGER NOT NULL)''',
          );
          await db.execute('''CREATE TABLE entries (
          id INTEGER PRIMARY KEY AUTOINCREMENT, wallet INTEGER NOT NULL REFERENCES wallets(id),
          target INTEGER REFERENCES wallets(id), kind TEXT NOT NULL,
          amount INTEGER NOT NULL CHECK(amount > 0), category TEXT NOT NULL,
          note TEXT NOT NULL, occurred INTEGER NOT NULL,
          CHECK ((kind = 'transfer' AND target IS NOT NULL AND target <> wallet)
            OR (kind IN ('income','expense') AND target IS NULL)))''');
          await db.execute(
            'CREATE INDEX entries_date ON entries(occurred DESC, id DESC)',
          );
          await db.execute('CREATE INDEX entries_wallet ON entries(wallet)');
          await db.execute('CREATE INDEX entries_target ON entries(target)');
          await _createBudgets(db);
          await _createSavings(db);
          await _createOrganization(db);
          await _createFinance(db);
          await _createBackupTables(db);
          await _createFinancialExtensions(db);
          await _createV8Extensions(db);
          await _createV9Extensions(db);
        },
      ),
    );
  }

  Future<void> _createOrganization(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE custom_categories (
      kind TEXT NOT NULL CHECK(kind IN ('income','expense')),
      name TEXT NOT NULL COLLATE NOCASE,
      PRIMARY KEY(kind, name)
    )''');
    await db.execute('''CREATE TABLE recurring_rules (
      id INTEGER PRIMARY KEY, kind TEXT NOT NULL CHECK(kind IN ('income','expense')),
      wallet INTEGER NOT NULL REFERENCES wallets(id), amount INTEGER NOT NULL CHECK(amount > 0),
      category TEXT NOT NULL, note TEXT NOT NULL, frequency TEXT NOT NULL CHECK(frequency IN ('weekly','monthly')),
      anchor_year INTEGER NOT NULL, anchor_month INTEGER NOT NULL, anchor_day INTEGER NOT NULL,
      ordinal INTEGER NOT NULL DEFAULT 0
    )''');
    await db.execute('''CREATE TABLE personal_lists (
      id INTEGER PRIMARY KEY, kind TEXT NOT NULL CHECK(kind IN ('shopping','wishlist')),
      title TEXT NOT NULL, done INTEGER NOT NULL DEFAULT 0 CHECK(done IN (0,1))
    )''');
  }

  Future<List<LedgerRow>> customCategories({
    bool includeArchived = false,
  }) async => (await _database).rawQuery(
    '''
      SELECT c.*, CASE WHEN a.name IS NULL THEN 0 ELSE 1 END AS archived
      FROM custom_categories c LEFT JOIN archived_categories a USING(kind, name)
      ${includeArchived ? '' : 'WHERE a.name IS NULL'} ORDER BY c.kind, c.name''',
  );

  Future<void> createCategory(
    EntryKind kind,
    String name, {
    String? parent,
  }) async {
    final label = name.trim();
    if (kind == EntryKind.transfer ||
        label.isEmpty ||
        label.length > 60 ||
        label.contains('/')) {
      throw ArgumentError('Invalid category');
    }
    final builtIn = kind == EntryKind.income
        ? incomeCategories
        : expenseCategories;
    final db = await _database;
    final fullName = parent == null ? label : '$parent / $label';
    if (builtIn.any((item) => item.toLowerCase() == fullName.toLowerCase())) {
      throw ArgumentError('Existing category');
    }
    if (parent != null &&
        (parent.contains('/') ||
            (!builtIn.contains(parent) &&
                (await db.query(
                  'custom_categories',
                  where:
                      'kind = ? AND name = ? AND NOT EXISTS (SELECT 1 FROM archived_categories WHERE kind = ? AND name = ?)',
                  whereArgs: [kind.name, parent, kind.name, parent],
                )).isEmpty))) {
      throw ArgumentError('Invalid parent category');
    }
    await db.insert('custom_categories', {'kind': kind.name, 'name': fullName});
  }

  Future<void> createRecurring({
    required EntryKind kind,
    required int wallet,
    required int amount,
    required String category,
    required String note,
    required DateTime first,
    required RepeatInterval interval,
  }) async {
    if (kind == EntryKind.transfer ||
        amount <= 0 ||
        amount > maxMinor ||
        category.isEmpty) {
      throw ArgumentError('Invalid recurring transaction');
    }
    await (await _database).insert('recurring_rules', {
      'kind': kind.name,
      'wallet': wallet,
      'amount': amount,
      'category': category,
      'note': note.trim(),
      'frequency': interval.name,
      'anchor_year': first.year,
      'anchor_month': first.month,
      'anchor_day': first.day,
    });
  }

  Future<List<LedgerRow>> recurringRules() async =>
      (await _database).query('recurring_rules', orderBy: 'id DESC');

  Future<void> stopRecurring(int id) async {
    await (await _database).delete(
      'recurring_rules',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> postRecurring(DateTime now) async {
    await (await _database).transaction((tx) async {
      for (final rule in await tx.query('recurring_rules')) {
        final first = DateTime(
          rule['anchor_year'] as int,
          rule['anchor_month'] as int,
          rule['anchor_day'] as int,
        );
        final interval = RepeatInterval.values.byName(
          rule['frequency'] as String,
        );
        final original = rule['ordinal'] as int;
        var ordinal = original;
        final batch = tx.batch();
        while (ordinal < original + 120) {
          final due = recurringDate(first, interval, ordinal);
          if (due.isAfter(now)) break;
          batch.insert('entries', {
            for (final key in ['kind', 'wallet', 'amount', 'category', 'note'])
              key: rule[key],
            'occurred': due.millisecondsSinceEpoch,
          });
          ordinal++;
        }
        if (ordinal != original) {
          batch.update(
            'recurring_rules',
            {'ordinal': ordinal},
            where: 'id = ?',
            whereArgs: [rule['id']],
          );
          await batch.commit(noResult: true);
        }
      }
    });
  }

  Future<List<LedgerRow>> listItems(String kind) async =>
      (await _database).query(
        'personal_lists',
        where: 'kind = ?',
        whereArgs: [kind],
        orderBy: 'done, id DESC',
      );

  Future<
    ({
      List<LedgerRow> categories,
      List<LedgerRow> days,
      int income,
      int expense,
    })
  >
  spendingReport(DateTime from, DateTime through, {int? wallet}) async {
    final start = DateTime(from.year, from.month, from.day);
    final end = DateTime(through.year, through.month, through.day + 1);
    if (!end.isAfter(start)) throw ArgumentError('Invalid date range');
    final bounds = [
      start.millisecondsSinceEpoch,
      end.millisecondsSinceEpoch,
      ?wallet,
    ];
    final filter = wallet == null ? '' : 'AND wallet = ?';
    return (await _database).transaction((tx) async {
      final groups = await tx.rawQuery(
        '''SELECT kind, category, SUM(amount) AS total FROM money_activity
        WHERE kind IN ('income','expense') AND occurred >= ? AND occurred < ? $filter
        GROUP BY kind, category ORDER BY total DESC''',
        bounds,
      );
      final days = await tx.rawQuery(
        '''SELECT date(occurred / 1000.0, 'unixepoch', 'localtime') AS day,
        SUM(CASE WHEN kind = 'expense' THEN amount ELSE 0 END) AS total,
        SUM(CASE WHEN kind = 'income' THEN amount ELSE 0 END) AS income
        FROM money_activity WHERE kind IN ('income','expense') AND occurred >= ? AND occurred < ? $filter
        GROUP BY day ORDER BY day''',
        bounds,
      );
      int sum(String kind) => groups
          .where((row) => row['kind'] == kind)
          .fold(0, (total, row) => total + (row['total'] as int));
      return (
        categories: groups.where((row) => row['kind'] == 'expense').toList(),
        days: days,
        income: sum('income'),
        expense: sum('expense'),
      );
    });
  }

  Future<List<LedgerRow>> reportActivity(
    DateTime from,
    DateTime through, {
    int? wallet,
    String? category,
  }) async {
    final start = DateTime(from.year, from.month, from.day);
    final end = DateTime(through.year, through.month, through.day + 1);
    return (await _database).rawQuery(
      '''
      SELECT kind, category, amount, occurred, wallets.name AS wallet_name
      FROM money_activity JOIN wallets ON wallets.id = money_activity.wallet
      WHERE kind IN ('income','expense') AND occurred >= ? AND occurred < ?
      ${wallet == null ? '' : 'AND wallet = ?'}
      ${category == null ? '' : "AND kind = 'expense' AND category = ?"}
      ORDER BY occurred DESC LIMIT 100''',
      [
        start.millisecondsSinceEpoch,
        end.millisecondsSinceEpoch,
        ?wallet,
        ?category,
      ],
    );
  }

  Future<void> addListItem(String kind, String title) async {
    final label = title.trim();
    if (label.isEmpty || label.length > 100) {
      throw ArgumentError('Invalid item');
    }
    await (await _database).insert('personal_lists', {
      'kind': kind,
      'title': label,
    });
  }

  Future<void> markListItem(int id, bool done) async {
    await (await _database).update(
      'personal_lists',
      {'done': done ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> removeListItem(int id) async {
    await (await _database).delete(
      'personal_lists',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> _createSavings(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE savings_goals (
      id INTEGER PRIMARY KEY, title TEXT NOT NULL, target INTEGER NOT NULL CHECK(target > 0)
    )''');
    await db.execute('''CREATE TABLE savings_movements (
      id INTEGER PRIMARY KEY, goal INTEGER NOT NULL REFERENCES savings_goals(id),
      amount INTEGER NOT NULL CHECK(amount <> 0), occurred INTEGER NOT NULL
    )''');
    await db.execute(
      'CREATE INDEX savings_goal_movements ON savings_movements(goal)',
    );
  }

  Future<void> createSavingsGoal(
    String title,
    int target, {
    String? targetDate,
    int? wallet,
  }) async {
    final name = title.trim();
    if (name.isEmpty || name.length > 60 || target <= 0 || target > maxMinor) {
      throw ArgumentError('Invalid savings goal');
    }
    if (targetDate != null && DateTime.tryParse(targetDate) == null) {
      throw ArgumentError('Invalid target date');
    }
    await (await _database).transaction((tx) async {
      final id = await tx.insert('savings_goals', {
        'title': name,
        'target': target,
      });
      if (targetDate != null || wallet != null) {
        await tx.insert('savings_goal_meta', {
          'goal': id,
          'target_date': targetDate,
          'wallet': wallet,
        });
      }
    });
  }

  Future<void> updateSavingsGoalMeta(
    int goal, {
    String? targetDate,
    int? wallet,
  }) async {
    if (targetDate != null && DateTime.tryParse(targetDate) == null) {
      throw ArgumentError('Invalid target date');
    }
    await (await _database).transaction((tx) async {
      if (targetDate == null && wallet == null) {
        await tx.delete(
          'savings_goal_meta',
          where: 'goal = ?',
          whereArgs: [goal],
        );
      } else {
        await tx.insert('savings_goal_meta', {
          'goal': goal,
          'target_date': targetDate,
          'wallet': wallet,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<List<LedgerRow>> savingsGoals() async => (await _database).rawQuery('''
    SELECT g.id, g.title, g.target, COALESCE(SUM(m.amount), 0) AS saved,
      meta.target_date, meta.wallet, w.name AS wallet_name
    FROM savings_goals g
    LEFT JOIN savings_movements m ON m.goal = g.id
    LEFT JOIN savings_goal_meta meta ON meta.goal = g.id
    LEFT JOIN wallets w ON w.id = meta.wallet
    GROUP BY g.id ORDER BY g.id DESC
  ''');

  Future<Map<int, int>> reservedSavingsByWallet() async {
    final rows = await (await _database).rawQuery('''
      SELECT meta.wallet, COALESCE(SUM(m.amount), 0) AS reserved
      FROM savings_goal_meta meta
      JOIN savings_movements m ON m.goal = meta.goal
      WHERE meta.wallet IS NOT NULL
      GROUP BY meta.wallet
    ''');
    return {
      for (final row in rows)
        row['wallet'] as int: (row['reserved'] as int).clamp(0, maxMinor),
    };
  }

  Future<List<LedgerRow>> savingsHistory(int goal) async =>
      (await _database).query(
        'savings_movements',
        where: 'goal = ?',
        whereArgs: [goal],
        orderBy: 'occurred DESC, id DESC',
        limit: 30,
      );

  Future<List<LedgerRow>> savingsMonthly(DateTime now) async =>
      (await _database).rawQuery(
        '''
      SELECT strftime('%Y-%m', occurred / 1000, 'unixepoch', 'localtime') AS month,
        SUM(CASE WHEN amount > 0 THEN amount ELSE 0 END) AS contributed,
        SUM(CASE WHEN amount < 0 THEN -amount ELSE 0 END) AS withdrawn,
        SUM(amount) AS net
      FROM savings_movements WHERE occurred >= ? AND occurred <= ?
      GROUP BY month ORDER BY month DESC''',
        [
          DateTime(now.year, now.month - 5).millisecondsSinceEpoch,
          now.millisecondsSinceEpoch,
        ],
      );

  Future<void> moveSavings(int goal, int amount) async {
    if (amount == 0 || amount.abs() > maxMinor) {
      throw ArgumentError('Invalid amount');
    }
    await (await _database).transaction((tx) async {
      if (amount < 0) {
        final rows = await tx.rawQuery(
          'SELECT COALESCE(SUM(amount), 0) AS saved FROM savings_movements WHERE goal = ?',
          [goal],
        );
        if ((rows.single['saved'] as int) < -amount) {
          throw StateError('Insufficient savings');
        }
      }
      await tx.insert('savings_movements', {
        'goal': goal,
        'amount': amount,
        'occurred': DateTime.now().millisecondsSinceEpoch,
      });
    });
  }

  Future<void> _createBudgets(DatabaseExecutor db) => db.execute('''
    CREATE TABLE budgets (
      period TEXT NOT NULL CHECK(period IN ('daily','weekly','monthly')),
      category TEXT NOT NULL,
      amount INTEGER NOT NULL CHECK(amount > 0),
      PRIMARY KEY(period, category)
    )''');

  Future<void> saveBudget(
    BudgetPeriod period,
    String category,
    int amount,
  ) async {
    if (amount <= 0 ||
        amount > maxMinor ||
        (category.isNotEmpty && !expenseCategories.contains(category))) {
      throw ArgumentError('Invalid budget');
    }
    await (await _database).insert('budgets', {
      'period': period.name,
      'category': category,
      'amount': amount,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteBudget(BudgetUsage budget) async {
    await (await _database).delete(
      'budgets',
      where: 'period = ? AND category = ?',
      whereArgs: [budget.period.name, budget.category],
    );
  }

  Future<List<BudgetUsage>> budgets(DateTime now) async {
    return (await _database).transaction((tx) async {
      final limits = await tx.query('budgets', orderBy: 'period, category');
      final results = <BudgetUsage>[];
      for (final period in BudgetPeriod.values) {
        final applicable = limits.where((row) => row['period'] == period.name);
        if (applicable.isEmpty) continue;
        final window = budgetWindow(period, now);
        final grouped = await tx.rawQuery(
          '''SELECT category, SUM(amount) AS spent
          FROM money_activity WHERE kind = 'expense' AND occurred >= ? AND occurred < ?
          GROUP BY category''',
          [
            window.start.millisecondsSinceEpoch,
            window.end.millisecondsSinceEpoch,
          ],
        );
        for (final row in applicable) {
          final category = row['category'] as String;
          final matching = grouped.where((entry) {
            final name = entry['category'] as String;
            return category.isEmpty ||
                name == category ||
                name.startsWith('$category / ');
          });
          results.add(
            BudgetUsage(
              period: period,
              category: category,
              limit: row['amount'] as int,
              spent: matching.fold(
                0,
                (sum, entry) => sum + (entry['spent'] as int),
              ),
            ),
          );
        }
      }
      return results;
    });
  }

  Future<
    ({int currentSpent, int previousSpent, int noSpendDays, int elapsedDays})
  >
  monthlyBudgetSummary(DateTime now) async {
    final monthStart = DateTime(now.year, now.month);
    final prevStart = DateTime(now.year, now.month - 1);
    final todayEnd = DateTime(now.year, now.month, now.day + 1);
    return (await _database).transaction((tx) async {
      final currRows = await tx.rawQuery(
        '''SELECT COALESCE(SUM(amount), 0) AS total FROM money_activity
        WHERE kind = 'expense' AND occurred >= ? AND occurred < ?''',
        [monthStart.millisecondsSinceEpoch, todayEnd.millisecondsSinceEpoch],
      );
      final prevRows = await tx.rawQuery(
        '''SELECT COALESCE(SUM(amount), 0) AS total FROM money_activity
        WHERE kind = 'expense' AND occurred >= ? AND occurred < ?''',
        [prevStart.millisecondsSinceEpoch, monthStart.millisecondsSinceEpoch],
      );
      final spendDaysRows = await tx.rawQuery(
        '''SELECT date(occurred / 1000.0, 'unixepoch', 'localtime') AS day,
          SUM(amount) AS total
        FROM money_activity
        WHERE kind = 'expense' AND amount > 0 AND occurred >= ? AND occurred < ?
        GROUP BY day HAVING total > 0''',
        [monthStart.millisecondsSinceEpoch, todayEnd.millisecondsSinceEpoch],
      );
      final elapsed = now.day;
      final noSpend = (elapsed - spendDaysRows.length).clamp(0, elapsed);
      return (
        currentSpent: currRows.single['total'] as int,
        previousSpent: prevRows.single['total'] as int,
        noSpendDays: noSpend,
        elapsedDays: elapsed,
      );
    });
  }

  Future<bool> hasDuplicateEntry({
    required EntryKind kind,
    required int wallet,
    required int amount,
    required String category,
    required DateTime date,
    int? target,
  }) async {
    final dayStart = DateTime(date.year, date.month, date.day);
    final dayEnd = DateTime(date.year, date.month, date.day + 1);
    final rows = await (await _database).rawQuery(
      '''SELECT 1 FROM entries e
      WHERE e.kind = ? AND e.wallet = ? AND e.amount = ? AND e.category = ? AND e.target IS ?
        AND e.occurred >= ? AND e.occurred < ?
        AND NOT EXISTS (SELECT 1 FROM entry_reversals x WHERE x.entry = e.id)
      LIMIT 1''',
      [
        kind.name,
        wallet,
        amount,
        category,
        target,
        dayStart.millisecondsSinceEpoch,
        dayEnd.millisecondsSinceEpoch,
      ],
    );
    return rows.isNotEmpty;
  }

  Future<void> dispose() async {
    if (_opened) await (await _database).close();
  }

  Future<void> addWallet(String name, String type, int opening) async {
    if (name.trim().isEmpty || opening < 0 || opening > maxMinor) {
      throw ArgumentError('Invalid wallet');
    }
    await (await _database).insert('wallets', {
      'name': name.trim(),
      'type': type,
      'opening': opening,
    });
  }

  Future<void> editWallet(int id, String name, String type) async {
    final label = name.trim();
    if (label.isEmpty ||
        label.length > 60 ||
        (type != 'Cash' && type != 'Bank')) {
      throw ArgumentError('Invalid wallet');
    }
    final updated = await (await _database).update(
      'wallets',
      {'name': label, 'type': type},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated != 1) throw StateError('Wallet no longer exists');
  }

  Future<void> saveEntry({
    int? id,
    required EntryKind kind,
    required int wallet,
    int? target,
    required int amount,
    required String category,
    required String note,
    required DateTime date,
    Uint8List? receipt,
  }) async {
    if (amount <= 0 ||
        amount > maxMinor ||
        (kind == EntryKind.transfer
            ? target == null || target == wallet
            : target != null)) {
      throw ArgumentError('Invalid transaction');
    }
    final values = {
      'kind': kind.name,
      'wallet': wallet,
      'target': target,
      'amount': amount,
      'category': category,
      'note': note.trim(),
      'occurred': date.millisecondsSinceEpoch,
    };
    if (receipt != null && (kind != EntryKind.expense || !_jpeg(receipt))) {
      throw const FormatException('Invalid receipt image');
    }
    await (await _database).transaction((tx) async {
      final int entry;
      if (id == null) {
        entry = await tx.insert('entries', values);
      } else {
        final links = await tx.rawQuery(
          '''SELECT 1 FROM refunds WHERE original = ? UNION ALL SELECT 1 FROM bill_payments WHERE entry = ?
          UNION ALL SELECT 1 FROM shared_expense_shares WHERE original = ? UNION ALL SELECT 1 FROM split_group_entries WHERE entry = ?
          UNION ALL SELECT 1 FROM entry_reversals WHERE entry = ? LIMIT 1''',
          [id, id, id, id, id],
        );
        if (links.isNotEmpty) {
          throw StateError('This transaction has linked records');
        }
        final changed = await tx.update(
          'entries',
          values,
          where: 'id = ?',
          whereArgs: [id],
        );
        if (changed != 1) throw StateError('Transaction no longer exists');
        entry = id;
      }
      if (receipt != null) {
        await tx.insert('receipts', {
          'entry': entry,
          'image': receipt,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<Uint8List?> delete(
    LedgerRow row,
  ) async => (await _database).transaction((tx) async {
    final id = row['id'];
    final linked = await tx.rawQuery(
      'SELECT 1 FROM split_group_entries WHERE entry = ? UNION ALL SELECT 1 FROM entry_reversals WHERE entry = ? LIMIT 1',
      [id, id],
    );
    if (linked.isNotEmpty) throw StateError('Use the linked reversal flow');
    final images = await tx.query(
      'receipts',
      columns: ['image'],
      where: 'entry = ?',
      whereArgs: [id],
    );
    await tx.delete('entries', where: 'id = ?', whereArgs: [id]);
    return images.isEmpty ? null : images.single['image'] as Uint8List;
  });

  Future<void> restore(LedgerRow row, {Uint8List? receipt}) async {
    if (row['reversed_at'] != null) {
      throw StateError('Reversed entries cannot be restored from undo');
    }
    final values = {...row}..remove('reversed_at');
    await (await _database).transaction((tx) async {
      await tx.insert('entries', values);
      if (receipt != null) {
        if (!_jpeg(receipt)) {
          throw const FormatException('Invalid receipt image');
        }
        await tx.insert('receipts', {'entry': row['id'], 'image': receipt});
      }
    });
  }

  Future<List<LedgerRow>> history({
    EntryCursor? before,
    EntryKind? kind,
    int? wallet,
    DateTime? from,
    DateTime? until,
    String search = '',
    bool mealsOnly = false,
  }) async {
    final query = search.trim();
    final parsedAmount = query.isEmpty ? null : parseMinor(query);
    final clauses = [
      if (before != null)
        '(entries.occurred < ? OR (entries.occurred = ? AND entries.id < ?))',
      if (mealsOnly)
        "entries.kind = 'expense' AND entries.category IN (?, ?, ?)"
      else if (kind != null)
        'entries.kind = ?',
      if (wallet != null) '(entries.wallet = ? OR entries.target = ?)',
      if (from != null) 'entries.occurred >= ?',
      if (until != null) 'entries.occurred < ?',
      if (query.isNotEmpty)
        '(instr(lower(entries.category), lower(?)) > 0 OR '
            'instr(lower(entries.note), lower(?)) > 0 OR '
            'instr(date(entries.occurred / 1000.0, \'unixepoch\', \'localtime\'), ?) > 0 OR '
            'EXISTS (SELECT 1 FROM wallets w WHERE (w.id = entries.wallet OR w.id = entries.target) AND instr(lower(w.name), lower(?)) > 0)'
            '${parsedAmount != null && parsedAmount > 0 ? ' OR entries.amount = ?' : ''})',
    ];
    final arguments = [
      if (before != null) ...[before.occurred, before.occurred, before.id],
      if (mealsOnly) ...trackedMeals else if (kind != null) kind.name,
      if (wallet != null) ...[wallet, wallet],
      if (from != null) from.millisecondsSinceEpoch,
      if (until != null) until.millisecondsSinceEpoch,
      if (query.isNotEmpty) ...[
        query,
        query,
        query,
        query,
        if (parsedAmount != null && parsedAmount > 0) parsedAmount,
      ],
    ];
    return (await _database).rawQuery(
      '''SELECT entries.*, x.reversed_at FROM entries
      LEFT JOIN entry_reversals x ON x.entry = entries.id
      ${clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}'}
      ORDER BY entries.occurred DESC, entries.id DESC
      LIMIT ${entryPageSize + 1}''',
      arguments,
    );
  }

  Future<List<LedgerRow>> mealTotals(
    DateTime now, {
    bool allFood = false,
    int? wallet,
  }) async {
    final week = budgetWindow(BudgetPeriod.weekly, now);
    final month = budgetWindow(BudgetPeriod.monthly, now);
    final first = week.start.isBefore(month.start) ? week.start : month.start;
    return (await _database).rawQuery(
      '''
      SELECT category,
        SUM(CASE WHEN occurred >= ? THEN amount ELSE 0 END) AS today,
        SUM(CASE WHEN occurred >= ? AND occurred < ? THEN amount ELSE 0 END) AS week,
        SUM(CASE WHEN occurred >= ? AND occurred < ? THEN amount ELSE 0 END) AS month
      FROM money_activity WHERE kind = 'expense'
        AND ${allFood ? "(category = 'Food and Drinks' OR category LIKE 'Food and Drinks / %')" : 'category IN (?, ?, ?)'}
        ${wallet == null ? '' : 'AND wallet = ?'}
        AND occurred >= ? AND occurred <= ?
      GROUP BY category ORDER BY category
    ''',
      [
        DateTime(now.year, now.month, now.day).millisecondsSinceEpoch,
        week.start.millisecondsSinceEpoch,
        week.end.millisecondsSinceEpoch,
        month.start.millisecondsSinceEpoch,
        month.end.millisecondsSinceEpoch,
        if (!allFood) ...trackedMeals,
        ?wallet,
        first.millisecondsSinceEpoch,
        now.millisecondsSinceEpoch,
      ],
    );
  }

  Future<
    ({
      List<LedgerRow> wallets,
      List<LedgerRow> entries,
      int income,
      int expense,
      List<int> week,
    })
  >
  snapshot() async {
    return (await _database).transaction((tx) async {
      final wallets = await tx.rawQuery('''SELECT w.*, w.opening +
        COALESCE((SELECT SUM(wallet_delta)
          FROM money_activity WHERE wallet = w.id), 0) +
        COALESCE((SELECT SUM(amount) FROM entries WHERE target = w.id AND NOT EXISTS (SELECT 1 FROM entry_reversals x WHERE x.entry = entries.id)), 0) AS balance,
        COALESCE((SELECT SUM(m.amount) FROM savings_goal_meta meta
          JOIN savings_movements m ON m.goal = meta.goal WHERE meta.wallet = w.id), 0) AS reserved
        FROM wallets w ORDER BY w.name''');
      final now = DateTime.now();
      final start = DateTime(now.year, now.month);
      final end = DateTime(now.year, now.month + 1);
      final totals = await tx.rawQuery(
        '''SELECT kind, SUM(amount) AS total FROM money_activity
        WHERE occurred >= ? AND occurred < ? GROUP BY kind''',
        [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
      );
      final byKind = {
        for (final row in totals) row['kind']: row['total'] as int,
      };
      final edges = [
        for (var i = 6; i >= -1; i--)
          DateTime(now.year, now.month, now.day - i).millisecondsSinceEpoch,
      ];
      final weekly = await tx.rawQuery(
        '''SELECT amount, occurred FROM money_activity
        WHERE kind = 'expense' AND occurred >= ? AND occurred < ?''',
        [edges.first, edges.last],
      );
      final week = List.filled(7, 0);
      for (final row in weekly) {
        final day = edges.lastIndexWhere(
          (edge) => edge <= (row['occurred'] as int),
        );
        week[day] += row['amount'] as int;
      }
      final entries = await tx.query(
        'entries',
        where:
            'NOT EXISTS (SELECT 1 FROM entry_reversals x WHERE x.entry = entries.id)',
        orderBy: 'occurred DESC, id DESC',
        limit: 20,
      );
      return (
        wallets: wallets,
        entries: entries,
        income: byKind['income'] ?? 0,
        expense: byKind['expense'] ?? 0,
        week: week,
      );
    });
  }
}
