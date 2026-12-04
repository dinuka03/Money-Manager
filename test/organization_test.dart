import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/ledger/ledger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test(
    'monthly rules keep their anchor and concurrent refreshes post once',
    () async {
      final ledger = Ledger(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(ledger.dispose);
      await ledger.addWallet('Cash', 'Cash', 1500);
      final wallet = (await ledger.snapshot()).wallets.single['id'] as int;
      await ledger.createRecurring(
        kind: EntryKind.expense,
        wallet: wallet,
        amount: 300,
        category: 'Bills',
        note: 'Rent',
        first: DateTime(2026, 1, 31),
        interval: RepeatInterval.monthly,
      );
      final date = DateTime(2026, 3, 31, 12);
      await Future.wait([
        ledger.postRecurring(date),
        ledger.postRecurring(date),
      ]);
      final history = await ledger.history();
      expect(
        history.map(
          (row) =>
              DateTime.fromMillisecondsSinceEpoch(row['occurred'] as int).day,
        ),
        [31, 28, 31],
      );
      expect((await ledger.snapshot()).wallets.single['balance'], 600);
      final report = await ledger.spendingReport(
        DateTime(2026, 2, 1),
        DateTime(2026, 3, 31),
      );
      expect(report.expense, 600);
      expect(report.income, 0);
      expect(report.days.map((row) => row['day']), [
        '2026-02-28',
        '2026-03-31',
      ]);
      await ledger.delete(history.first);
      await ledger.postRecurring(date);
      expect(await ledger.history(), hasLength(2));
      await ledger.stopRecurring(
        (await ledger.recurringRules()).single['id'] as int,
      );
      await ledger.postRecurring(DateTime(2026, 4, 30, 12));
      expect(await ledger.history(), hasLength(2));
    },
  );

  test(
    'v3 records remain accessible alongside new category and list tables',
    () async {
      final dir = await Directory.systemTemp.createTemp('moneytrack_v3_');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/ledger.db';
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 3,
          onCreate: (db, _) async {
            await db.execute(
              'CREATE TABLE savings_goals (id INTEGER PRIMARY KEY, title TEXT, target INTEGER)',
            );
            await db.execute(
              'CREATE TABLE savings_movements (goal INTEGER, amount INTEGER)',
            );
            await db.insert('savings_goals', {
              'id': 1,
              'title': 'Trip',
              'target': 8000,
            });
            await db.insert('savings_movements', {'goal': 1, 'amount': 2500});
          },
        ),
      );
      await old.close();
      final ledger = Ledger(factory: databaseFactoryFfi, path: path);
      addTearDown(ledger.dispose);
      expect((await ledger.savingsGoals()).single['saved'], 2500);
      await ledger.createCategory(
        EntryKind.expense,
        'Internet',
        parent: 'Bills',
      );
      expect(
        (await ledger.customCategories()).single['name'],
        'Bills / Internet',
      );
      await expectLater(
        ledger.createCategory(EntryKind.expense, 'Bills'),
        throwsArgumentError,
      );
      await ledger.addListItem('shopping', 'Rice');
      final item = (await ledger.listItems('shopping')).single;
      await ledger.markListItem(item['id'] as int, true);
      expect((await ledger.listItems('shopping')).single['done'], 1);
      expect(await ledger.listItems('wishlist'), isEmpty);
      await ledger.createCategory(
        EntryKind.expense,
        'Internet',
        parent: 'Bills',
      );
      expect(
        (await ledger.customCategories()).single['name'],
        'Bills / Internet',
      );
      await ledger.addListItem('shopping', 'Rice');
      await ledger.addListItem('wishlist', 'Desktop');
      final id = (await ledger.listItems('shopping')).single['id'] as int;
      await ledger.markListItem(id, true);
      expect((await ledger.listItems('shopping')).single['done'], 1);
      expect((await ledger.listItems('wishlist')).single['title'], 'Desktop');
    },
  );
}
