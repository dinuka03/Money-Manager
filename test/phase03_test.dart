import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/budgets/budget.dart';
import 'package:moneytrack/features/l10n/app_l10n.dart';
import 'package:moneytrack/features/ledger/ledger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<Ledger> openMemoryLedger(String suffix) async {
    final dir = await Directory.systemTemp.createTemp('moneytrack_p3_');
    addTearDown(() => dir.delete(recursive: true));
    return Ledger(factory: databaseFactoryFfi, path: '${dir.path}/$suffix.db');
  }

  test('duplicate detection matches same day only', () async {
    final ledger = await openMemoryLedger('dup');
    addTearDown(ledger.dispose);

    await ledger.addWallet('Cash', 'Cash', 50000);
    final walletId = (await ledger.snapshot()).wallets.single['id'] as int;
    final day = DateTime(2026, 12, 6, 10, 0);

    await ledger.saveEntry(
      kind: EntryKind.expense,
      wallet: walletId,
      amount: 12500,
      category: 'Food and Drinks / Lunch',
      note: 'Rice',
      date: day,
    );

    expect(
      await ledger.hasDuplicateEntry(
        kind: EntryKind.expense,
        wallet: walletId,
        amount: 12500,
        category: 'Food and Drinks / Lunch',
        date: DateTime(2026, 12, 6, 18, 0),
      ),
      isTrue,
    );
    expect(
      await ledger.hasDuplicateEntry(
        kind: EntryKind.expense,
        wallet: walletId,
        amount: 12500,
        category: 'Food and Drinks / Lunch',
        date: DateTime(2026, 12, 7, 10, 0),
      ),
      isFalse,
    );
  });

  test('historical split reversal isolates single entry', () async {
    final ledger = await openMemoryLedger('legacy_split');
    addTearDown(ledger.dispose);

    await ledger.addWallet('Cash', 'Cash', 100000);
    final walletId = (await ledger.snapshot()).wallets.single['id'] as int;
    final when = DateTime(2026, 12, 5, 12, 0);

    // Insert two identical legacy split rows without split_group_entries.
    for (var i = 0; i < 2; i++) {
      await ledger.saveEntry(
        kind: EntryKind.expense,
        wallet: walletId,
        amount: 20000,
        category: 'Shopping',
        note: 'Split expense: Market',
        date: when,
      );
    }

    final rows = await ledger.history();
    expect(rows.length, 2);
    await ledger.reverseSplitEntry(rows.first['id'] as int);

    final snap = await ledger.snapshot();
    expect(snap.wallets.single['balance'], 80000);
    final info = await ledger.entryReversalInfo(rows.first['id'] as int);
    expect(info.reversedAt, isNotNull);
    expect(info.splitGroupId, isNull);
  });

  test('English and Sinhala localization and budget alert thresholds', () {
    const en = S(false);
    const si = S(true);
    expect(en.income, 'Income');
    expect(si.income, 'ආදායම');
    const meal = 'Food and Drinks / Breakfast';
    expect(si.category(meal), isNot(en.category(meal)));

    const near = BudgetUsage(
      period: BudgetPeriod.daily,
      category: '',
      limit: 10000,
      spent: 8000,
    );
    expect(near.nearLimit, isTrue);
    expect(near.reached, isFalse);

    const over = BudgetUsage(
      period: BudgetPeriod.daily,
      category: '',
      limit: 10000,
      spent: 10000,
    );
    expect(over.reached, isTrue);
  });

  testWidgets('AppL10n provides Sinhala strings', (tester) async {
    late String label;
    await tester.pumpWidget(
      AppL10n(
        si: true,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(
            builder: (context) {
              label = AppL10n.of(context).personalFinance;
              return Text(label);
            },
          ),
        ),
      ),
    );
    expect(label, 'පුද්ගලික මූල්‍ය');
  });
}
