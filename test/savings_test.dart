import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/ledger/ledger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test(
    'savings movements never enter wallet balances, income or expenses',
    () async {
      final ledger = Ledger(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(ledger.dispose);
      await ledger.addWallet('Cash', 'Cash', 1500);
      await ledger.createSavingsGoal('Emergency fund', 2300);
      final goal = (await ledger.savingsGoals()).single['id'] as int;
      await ledger.moveSavings(goal, 500);
      await ledger.moveSavings(goal, -200);
      await expectLater(ledger.moveSavings(goal, -301), throwsStateError);
      expect((await ledger.savingsGoals()).single['saved'], 300);
      final ledgerState = await ledger.snapshot();
      expect(ledgerState.wallets.single['balance'], 1500);
      expect(ledgerState.income, 0);
      expect(ledgerState.expense, 0);
      expect(ledgerState.entries, isEmpty);
    },
  );

  test('version 2 budget data survives migration to version 3', () async {
    final dir = await Directory.systemTemp.createTemp('moneytrack_v2_');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/ledger.db';
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE wallets (id INTEGER PRIMARY KEY, name TEXT, type TEXT, opening INTEGER)',
          );
          await db.execute(
            'CREATE TABLE budgets(period TEXT, category TEXT, amount INTEGER)',
          );
          await db.insert('budgets', {
            'period': 'daily',
            'category': '',
            'amount': 3210,
          });
        },
      ),
    );
    await old.close();
    final ledger = Ledger(factory: databaseFactoryFfi, path: path);
    await ledger.createSavingsGoal('Trip', 8000);
    expect((await ledger.savingsGoals()).single['target'], 8000);
    await ledger.dispose();
    final migrated = await databaseFactoryFfi.openDatabase(path);
    addTearDown(migrated.close);
    expect(await migrated.getVersion(), 9);
    expect((await migrated.query('budgets')).single['amount'], 3210);
  });
}
