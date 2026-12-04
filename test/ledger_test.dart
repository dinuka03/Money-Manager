import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/ledger/ledger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test(
    'history pagination separates entries sharing the same timestamp',
    () async {
      final ledger = Ledger(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(ledger.dispose);
      await ledger.addWallet('Cash', 'Cash', 0);
      final wallet = (await ledger.snapshot()).wallets.single['id'] as int;
      final date = DateTime(2026, 1, 1);
      for (var index = 0; index < 65; index++) {
        await ledger.saveEntry(
          kind: EntryKind.expense,
          wallet: wallet,
          amount: 100,
          category: 'Food and Drinks',
          note: index.isEven ? 'Lunch' : 'Dinner',
          date: date,
        );
      }
      final start = await ledger.history(search: 'lunch', wallet: wallet);
      expect(start, hasLength(entryPageSize + 1));
      final cursor = start[entryPageSize - 1];
      final end = await ledger.history(
        search: 'lunch',
        wallet: wallet,
        before: (occurred: cursor['occurred'] as int, id: cursor['id'] as int),
      );
      expect(end, hasLength(3));
      expect(end.first['id'], start.last['id']);
      expect(await ledger.history(from: DateTime(2026, 1, 2)), isEmpty);
    },
  );

  test(
    'transfers preserve net balance and never inflate income or expenses',
    () async {
      final ledger = Ledger(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(ledger.dispose);
      await ledger.addWallet('Cash', 'Cash', 10000);
      await ledger.addWallet('Bank', 'Bank', 5000);
      final wallets = (await ledger.snapshot()).wallets;
      final bank = wallets.first['id'] as int;
      final cash = wallets.last['id'] as int;
      final today = DateTime.now();

      await ledger.saveEntry(
        kind: EntryKind.income,
        wallet: cash,
        amount: 1000,
        category: 'Salary',
        note: '',
        date: today,
      );
      await ledger.saveEntry(
        kind: EntryKind.transfer,
        wallet: cash,
        target: bank,
        amount: 2500,
        category: 'Transfer',
        note: '',
        date: today,
      );
      await ledger.saveEntry(
        kind: EntryKind.expense,
        wallet: bank,
        amount: 300,
        category: 'Food and Drinks',
        note: '',
        date: today,
      );
      final result = await ledger.snapshot();
      expect(result.income, 1000);
      expect(result.expense, 300);
      expect(result.week.last, 300);
      expect(result.wallets.map((row) => row['balance']), [7200, 8500]);

      final transfer = result.entries.singleWhere(
        (row) => row['kind'] == 'transfer',
      );
      await ledger.delete(transfer);
      expect((await ledger.snapshot()).wallets.map((row) => row['balance']), [
        4700,
        11000,
      ]);
      await ledger.restore(transfer);
      expect((await ledger.snapshot()).wallets.map((row) => row['balance']), [
        7200,
        8500,
      ]);

      await expectLater(
        ledger.saveEntry(
          kind: EntryKind.transfer,
          wallet: cash,
          target: cash,
          amount: 100,
          category: 'Transfer',
          note: '',
          date: today,
        ),
        throwsArgumentError,
      );
      expect((await ledger.snapshot()).entries, hasLength(3));
    },
  );
}
