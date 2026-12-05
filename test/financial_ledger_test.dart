import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/ledger/ledger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Ledger ledger;
  late int wallet;

  setUp(() async {
    ledger = Ledger(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    await ledger.addWallet('Cash', 'Cash', 10000);
    wallet = (await ledger.snapshot()).wallets.single['id'] as int;
  });
  tearDown(() => ledger.dispose());

  test(
    'debt cash movements conserve principal and stay out of income and expenses',
    () async {
      final now = DateTime.now();
      await ledger.createDebt(
        title: 'Borrowed',
        direction: DebtDirection.borrowed,
        wallet: wallet,
        principal: 2000,
        date: now,
      );
      await ledger.createDebt(
        title: 'Lent',
        direction: DebtDirection.lent,
        wallet: wallet,
        principal: 1000,
        date: now,
      );
      final debts = await ledger.debtsWithBalances();
      final borrowed =
          debts.firstWhere((row) => row['direction'] == 'borrowed')['id']
              as int;
      final lent =
          debts.firstWhere((row) => row['direction'] == 'lent')['id'] as int;
      await ledger.repayDebt(borrowed, wallet, 700, now);
      await ledger.repayDebt(lent, wallet, 400, now);
      await expectLater(
        ledger.repayDebt(lent, wallet, 601, now),
        throwsStateError,
      );
      final state = await ledger.snapshot();
      expect(state.wallets.single['balance'], 10700);
      expect(state.income, 0);
      expect(state.expense, 0);
      expect(
        (await ledger.debtsWithBalances()).map((row) => row['outstanding']),
        [600, 1300],
      );
    },
  );

  test(
    'partial refunds reduce expense reports and cannot exceed the original',
    () async {
      final now = DateTime.now();
      await ledger.saveEntry(
        kind: EntryKind.expense,
        wallet: wallet,
        amount: 1500,
        category: 'Food and Drinks / Lunch',
        note: '',
        date: now,
      );
      final entry = (await ledger.history()).single;
      final id = entry['id'] as int;
      await ledger.recordRefund(id, 400, now);
      await expectLater(ledger.recordRefund(id, 1101, now), throwsStateError);
      await expectLater(
        ledger.delete(entry),
        throwsA(isA<DatabaseException>()),
      );
      final report = await ledger.spendingReport(now, now, wallet: wallet);
      expect(report.income, 0);
      expect(report.expense, 1100);
      expect(report.days.single['total'], 1100);
      final activity = await ledger.reportActivity(
        now,
        now,
        wallet: wallet,
        category: 'Food and Drinks / Lunch',
      );
      expect(
        activity.map((row) => row['amount']),
        unorderedEquals([1500, -400]),
      );
      expect((await ledger.mealTotals(now)).single['month'], 1100);
      expect((await ledger.snapshot()).wallets.single['balance'], 8900);
    },
  );

  test('split expenses either post all category lines or none', () async {
    final now = DateTime.now();
    final parts = [
      (category: 'Shopping', amount: 300),
      (category: 'Bills', amount: 700),
    ];
    await expectLater(
      ledger.saveSplitExpense(
        wallet: wallet,
        total: 1001,
        parts: parts,
        date: now,
        note: '',
      ),
      throwsArgumentError,
    );
    expect(await ledger.history(), isEmpty);
    await ledger.saveSplitExpense(
      wallet: wallet,
      total: 1000,
      parts: parts,
      date: now,
      note: 'Receipt',
    );
    expect((await ledger.snapshot()).expense, 1000);
    expect(await ledger.history(), hasLength(2));
  });

  test(
    'interest is separate from principal and reversal is idempotent',
    () async {
      final now = DateTime.now();
      await ledger.createDebt(
        title: 'Loan',
        direction: DebtDirection.borrowed,
        wallet: wallet,
        principal: 2000,
        interest: 300,
        date: now,
      );
      final id = (await ledger.debtsWithBalances()).single['id'] as int;
      await ledger.repayDebt(id, wallet, 800, now, interest: 100);
      await expectLater(
        ledger.repayDebt(id, wallet, 0, now, interest: 201),
        throwsStateError,
      );
      expect((await ledger.snapshot()).expense, 100);
      expect((await ledger.snapshot()).wallets.single['balance'], 11100);
      final rows = await ledger.debtRepayments(id);
      final payment =
          rows.singleWhere((row) => row['component'] == 'interest')['id']
              as int;
      await ledger.reverseFinancialRecord('interest', payment);
      await ledger.reverseFinancialRecord('interest', payment);
      final debt = (await ledger.debtsWithBalances()).single;
      expect(debt['principal_due'], 1200);
      expect(debt['interest_due'], 300);
      expect((await ledger.snapshot()).wallets.single['balance'], 11200);
      expect((await ledger.snapshot()).expense, 0);
    },
  );

  test(
    'shared settlements reduce spending once and coordinate with refunds',
    () async {
      final now = DateTime.now();
      await ledger.saveEntry(
        kind: EntryKind.expense,
        wallet: wallet,
        amount: 1000,
        category: 'Food and Drinks / Lunch',
        note: '',
        date: now,
      );
      final expense = (await ledger.history()).single['id'] as int;
      await ledger.addExpenseShare(expense, 'Person A', 400);
      await ledger.recordRefund(expense, 200, now);
      await expectLater(
        ledger.recordRefund(expense, 401, now),
        throwsStateError,
      );
      final share = (await ledger.expenseShares(expense)).single['id'] as int;
      await ledger.settleExpenseShare(share, wallet, 300, now);
      await expectLater(
        ledger.settleExpenseShare(share, wallet, 101, now),
        throwsStateError,
      );
      final food = (await ledger.mealTotals(
        now,
        allFood: true,
        wallet: wallet,
      )).single;
      expect(food['today'], 500);
      expect((await ledger.snapshot()).income, 0);
      expect((await ledger.snapshot()).wallets.single['balance'], 9500);
      final receipt = (await ledger.shareReceipts(share)).single['id'] as int;
      await ledger.reverseFinancialRecord('settlement', receipt);
      final refund = (await ledger.refundHistory(expense)).single['id'] as int;
      await ledger.reverseFinancialRecord('refund', refund);
      expect((await ledger.snapshot()).expense, 1000);
      expect((await ledger.expenseShares(expense)).single['received'], 0);
      await ledger.restoreRows(await ledger.backupRows(), preferences: '{}');
      expect(
        (await ledger.shareReceipts(share)).single['reversed_at'],
        isNotNull,
      );
    },
  );

  test(
    'renaming and archiving a category preserve balances and child records',
    () async {
      final now = DateTime.now();
      await ledger.createCategory(EntryKind.expense, 'Travel');
      await ledger.createCategory(EntryKind.expense, 'Rail', parent: 'Travel');
      await ledger.saveEntry(
        kind: EntryKind.expense,
        wallet: wallet,
        amount: 450,
        category: 'Travel / Rail',
        note: '',
        date: now,
      );
      await ledger.renameCategory(EntryKind.expense, 'Travel', 'Trips');
      await ledger.archiveCategory(EntryKind.expense, 'Trips', true);
      expect(await ledger.customCategories(), isEmpty);
      expect(
        await ledger.customCategories(includeArchived: true),
        hasLength(2),
      );
      expect((await ledger.history()).single['category'], 'Trips / Rail');
      expect((await ledger.snapshot()).expense, 450);
      await expectLater(
        ledger.archiveCategory(EntryKind.expense, 'Trips / Rail', false),
        throwsStateError,
      );
      await ledger.archiveCategory(EntryKind.expense, 'Trips', false);
      expect((await ledger.customCategories()).single['name'], 'Trips');
    },
  );

  test(
    'bill payment posts once per occurrence and keeps its month-end anchor',
    () async {
      final due = DateTime(2026, 1, 31);
      await ledger.createBill(
        title: 'Internet',
        amount: 1000,
        wallet: wallet,
        category: 'Bills',
        due: due,
        repeat: RepeatInterval.monthly,
        subscription: true,
      );
      final id = (await ledger.bills()).single['id'] as int;
      await ledger.payBill(id, '2026-01-31', due);
      await expectLater(
        ledger.payBill(id, '2026-01-31', due),
        throwsStateError,
      );
      expect((await ledger.bills()).single['next_due'], '2026-02-28');
      await ledger.payBill(id, '2026-02-28', DateTime(2026, 2, 28));
      expect((await ledger.bills()).single['next_due'], '2026-03-31');
      final report = await ledger.spendingReport(due, DateTime(2026, 3, 31));
      expect(report.expense, 2000);
      expect(await ledger.history(), hasLength(2));
    },
  );

  test('v4 wallet and entry survive finance migration with original IDs', () async {
    final folder = await Directory.systemTemp.createTemp('moneytrack_v4_');
    addTearDown(() => folder.delete(recursive: true));
    final path = '${folder.path}/ledger.db';
    final now = DateTime.now();
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 4,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE savings_goals (id INTEGER PRIMARY KEY, title TEXT, target INTEGER)',
          );
          await db.execute(
            'CREATE TABLE savings_movements (id INTEGER PRIMARY KEY, goal INTEGER REFERENCES savings_goals(id), amount INTEGER, occurred INTEGER)',
          );
          await db.execute(
            'CREATE TABLE wallets(id INTEGER PRIMARY KEY, name TEXT, opening INTEGER)',
          );
          await db.execute(
            'CREATE TABLE entries(id INTEGER PRIMARY KEY, kind TEXT, wallet INTEGER, target INTEGER, category TEXT, amount INTEGER, occurred INTEGER)',
          );
          await db.insert('wallets', {
            'id': 2,
            'name': 'Old cash',
            'opening': 5000,
          });
          await db.insert('entries', {
            'id': 7,
            'kind': 'expense',
            'wallet': 2,
            'category': 'Bills',
            'amount': 1200,
            'occurred': now.millisecondsSinceEpoch,
          });
        },
      ),
    );
    await old.close();
    final upgraded = Ledger(factory: databaseFactoryFfi, path: path);
    addTearDown(upgraded.dispose);
    await upgraded.recordRefund(7, 200, now);
    expect((await upgraded.snapshot()).wallets.single['balance'], 4000);
    expect((await upgraded.history()).single['id'], 7);
  });
}
