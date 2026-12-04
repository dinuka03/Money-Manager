import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/ledger/ledger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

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
