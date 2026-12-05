import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/l10n/app_l10n.dart';
import 'package:moneytrack/features/ledger/ledger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Ledger ledger;
  late int wallet;
  final date = DateTime(2026, 12, 5, 12);

  setUp(() async {
    ledger = Ledger(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    await ledger.addWallet('Cash', 'Cash', 10000);
    wallet = (await ledger.snapshot()).wallets.single['id'] as int;
  });
  tearDown(() => ledger.dispose());

  test(
    'bill reversal and replacement keep both records and the calendar anchor',
    () async {
      await ledger.createBill(
        title: 'Internet',
        amount: 500,
        wallet: wallet,
        category: 'Bills',
        due: date,
        repeat: RepeatInterval.monthly,
      );
      final bill = (await ledger.bills()).single['id'] as int;
      await ledger.payBill(bill, '2026-12-05', date);
      final original =
          (await ledger.billPaymentHistory(bill)).single['entry'] as int;
      await ledger.reverseBillPayment(original);
      expect((await ledger.bills()).single['next_due'], '2026-12-05');
      expect((await ledger.snapshot()).wallets.single['balance'], 10000);
      await ledger.payBill(bill, '2026-12-05', date);
      await ledger.reverseBillPayment(original);
      expect((await ledger.bills()).single['next_due'], '2027-01-05');
      expect((await ledger.snapshot()).wallets.single['balance'], 9500);
      final history = await ledger.billPaymentHistory(bill);
      expect(history, hasLength(2));
      expect(history.last['entry'], original);
      expect(history.last['reversed_at'], isNotNull);
      await ledger.restoreRows(await ledger.backupRows(), preferences: '{}');
      expect(await ledger.billPaymentHistory(bill), history);
    },
  );

  test(
    'a linked refund blocks a whole split reversal until corrected',
    () async {
      await ledger.saveSplitExpense(
        wallet: wallet,
        total: 600,
        parts: [
          (category: 'Food and Drinks', amount: 200),
          (category: 'Bills', amount: 400),
        ],
        date: date,
        note: '',
      );
      final entries = await ledger.history();
      final entry = entries.first['id'] as int;
      final group = (await ledger.entryReversalInfo(entry)).splitGroupId!;
      await ledger.recordRefund(entry, 100, date);
      await expectLater(ledger.reverseSplitGroup(group), throwsStateError);
      expect((await ledger.snapshot()).wallets.single['balance'], 9500);
      await expectLater(ledger.delete(entries.first), throwsStateError);
      final refund = (await ledger.refundHistory(entry)).single['id'] as int;
      await ledger.reverseFinancialRecord('refund', refund);
      await ledger.reverseSplitGroup(group);
      expect((await ledger.snapshot()).wallets.single['balance'], 10000);
      expect(
        (await ledger.history()).every((row) => row['reversed_at'] != null),
        isTrue,
      );
      await expectLater(
        ledger.recordRefund(entry, 100, date),
        throwsStateError,
      );
    },
  );

  test(
    'reservations and monthly planning keep cash and historical amounts separate',
    () async {
      await ledger.createSavingsGoal(
        'Trip',
        5000,
        targetDate: '2026-12-10',
        wallet: wallet,
      );
      final goal = (await ledger.savingsGoals()).single;
      await ledger.moveSavings(goal['id'] as int, 1000);
      final before = (await ledger.snapshot()).wallets.single;
      expect(before['reserved'], 1000);
      expect(before['balance'], 10000);
      await ledger.saveEntry(
        kind: EntryKind.expense,
        wallet: wallet,
        amount: 400,
        category: 'Food and Drinks',
        note: '',
        date: date,
      );
      final expense = (await ledger.history()).single['id'] as int;
      await ledger.recordRefund(expense, 400, date);
      final summary = await ledger.monthlyBudgetSummary(date);
      expect(summary.currentSpent, 0);
      expect(summary.noSpendDays, 4);
      expect(
        await ledger.hasDuplicateEntry(
          kind: EntryKind.expense,
          wallet: wallet,
          amount: 400,
          category: 'Food and Drinks',
          date: date,
        ),
        isTrue,
      );
    },
  );

  testWidgets('Sinhala labels leave canonical category identifiers intact', (
    tester,
  ) async {
    await tester.pumpWidget(
      AppL10n(
        si: true,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Text(AppL10n.of(context).category('Salary')),
          ),
        ),
      ),
    );
    expect(find.text(const S(true).category('Salary')), findsOneWidget);
    expect(find.text('Salary'), findsNothing);
    expect(const S(false).category('Salary'), 'Salary');
    expect(const S(true).category('My custom label'), 'My custom label');
  });
}
