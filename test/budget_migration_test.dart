import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/budgets/budget.dart';
import 'package:moneytrack/features/ledger/ledger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test(
    'v1 records survive upgrade and budgets count qualifying expenses',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'moneytrack_test_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}/moneytrack.db';
      final now = DateTime(2026, 12, 7, 12);
      final original = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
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
          },
        ),
      );
      await original.insert('wallets', {
        'id': 1,
        'name': 'Cash',
        'type': 'Cash',
        'opening': 10000,
      });
      await original.insert('entries', {
        'kind': 'expense',
        'wallet': 1,
        'amount': 800,
        'category': 'Food and Drinks / Lunch',
        'note': 'Preserve me',
        'occurred': now.millisecondsSinceEpoch,
      });
      await original.close();

      final ledger = Ledger(factory: databaseFactoryFfi, path: path);
      addTearDown(ledger.dispose);
      final state = await ledger.snapshot();
      expect(state.wallets.single['balance'], 9200);
      expect(state.entries.single['note'], 'Preserve me');
      expect(await ledger.budgets(now), isEmpty);
      await ledger.saveBudget(BudgetPeriod.daily, 'Food and Drinks', 1000);
      await ledger.saveBudget(BudgetPeriod.weekly, '', 800);
      await ledger.saveEntry(
        kind: EntryKind.expense,
        wallet: 1,
        amount: 100,
        category: 'Transport',
        note: '',
        date: now,
      );

      final usage = await ledger.budgets(now);
      expect(usage.first.spent, 800);
      expect(usage.first.remaining, 200);
      expect(usage.first.nearLimit, isTrue);
      expect(usage.first.reached, isFalse);
      expect(usage.last.spent, 900);
      expect(usage.last.reached, isTrue);
      expect((await ledger.budgets(DateTime(2026, 12, 8))).first.spent, 0);
    },
  );
}
