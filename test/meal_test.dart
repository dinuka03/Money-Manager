import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/ledger/ledger.dart';
import 'package:moneytrack/features/reminders/reminder_bridge.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test(
    'meal totals and history exclude income and non-meal expenses',
    () async {
      final ledger = Ledger(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(ledger.dispose);
      await ledger.addWallet('Cash', 'Cash', 0);
      final wallet = (await ledger.snapshot()).wallets.single['id'] as int;
      final now = DateTime(2026, 12, 7, 20);
      for (final (kind, category, amount, date) in [
        (EntryKind.expense, trackedMeals[0], 500, now),
        (EntryKind.expense, trackedMeals[0], 100, DateTime(2026, 12, 6)),
        (EntryKind.expense, 'Food and Drinks / Snacks', 900, now),
        (EntryKind.income, trackedMeals[0], 800, now),
      ]) {
        await ledger.saveEntry(
          kind: kind,
          wallet: wallet,
          amount: amount,
          category: category,
          note: '',
          date: date,
        );
      }
      final report = (await ledger.mealTotals(now)).single;
      expect(report['week'], 500);
      expect(report['month'], 600);
      expect(await ledger.history(mealsOnly: true), hasLength(2));
    },
  );

  test('dashboard selects the next enabled meal only', () {
    final now = DateTime(2026, 12, 7, 10);
    final next = nextMealReminder({
      'reminders': [
        {
          'id': 1,
          'title': 'Breakfast',
          'enabled': true,
          'next': DateTime(2026, 12, 7, 9).millisecondsSinceEpoch,
        },
        {
          'id': 2,
          'title': 'Lunch',
          'enabled': true,
          'next': DateTime(2026, 12, 7, 13).millisecondsSinceEpoch,
        },
        {
          'id': 3,
          'title': 'Dinner',
          'enabled': false,
          'next': DateTime(2026, 12, 7, 11).millisecondsSinceEpoch,
        },
      ],
    }, now);
    expect(next?.title, 'Lunch');
    expect(mealCategories.values, trackedMeals);
  });
}
