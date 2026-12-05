import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/ledger/ledger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  // Phase 02 automated SQLite and feature tests.
  sqfliteFfiInit();

  Future<Ledger> openMemoryLedger(String suffix) async {
    final dir = await Directory.systemTemp.createTemp('moneytrack_p2_');
    addTearDown(() => dir.delete(recursive: true));
    return Ledger(factory: databaseFactoryFfi, path: '${dir.path}/$suffix.db');
  }

  test('planner tasks support create, edit, toggle and delete', () async {
    final ledger = await openMemoryLedger('planner');
    addTearDown(ledger.dispose);

    await ledger.savePlannerTask(
      title: 'Pay electricity',
      dueDay: '2026-12-06',
    );
    var tasks = await ledger.plannerTasks();
    expect(tasks.length, 1);
    expect(tasks.single['title'], 'Pay electricity');
    expect(tasks.single['done'], 0);

    final id = tasks.single['id'] as int;
    await ledger.savePlannerTask(
      id: id,
      title: 'Pay water bill',
      dueDay: '2026-12-07',
    );
    await ledger.togglePlannerTask(id, true);
    tasks = await ledger.plannerTasks();
    expect(tasks.single['title'], 'Pay water bill');
    expect(tasks.single['due_day'], '2026-12-07');
    expect(tasks.single['done'], 1);

    await ledger.deletePlannerTask(id);
    expect(await ledger.plannerTasks(), isEmpty);
  });

  test('templates and search by amount, wallet and date', () async {
    final ledger = await openMemoryLedger('templates_search');
    addTearDown(ledger.dispose);

    await ledger.addWallet('Cash', 'Cash', 50000);
    await ledger.addWallet('Bank', 'Bank', 100000);
    final snap = await ledger.snapshot();
    final cashId =
        snap.wallets.firstWhere((w) => w['name'] == 'Cash')['id'] as int;

    await ledger.saveExpenseTemplate(
      title: 'Morning tea',
      wallet: cashId,
      category: 'Food and Drinks / Tea and Drinks',
      amount: 15000,
      note: 'Kiosk',
    );
    final templates = await ledger.expenseTemplates();
    expect(templates.length, 1);
    expect(templates.single['wallet_name'], 'Cash');

    await ledger.saveEntry(
      kind: EntryKind.expense,
      wallet: cashId,
      amount: 15000,
      category: 'Food and Drinks / Tea and Drinks',
      note: 'Kiosk',
      date: DateTime(2026, 12, 5, 9, 0),
    );

    expect((await ledger.history(search: '150')).length, 1);
    expect((await ledger.history(search: 'Cash')).length, 1);
    expect((await ledger.history(search: '2026-12-05')).length, 1);
    expect((await ledger.history(search: 'Kiosk')).length, 1);
    expect((await ledger.history(search: '999')).length, 0);

    await ledger.deleteExpenseTemplate(templates.single['id'] as int);
    expect(await ledger.expenseTemplates(), isEmpty);
  });

  test('schema 8 backup restores cleanly into schema 9', () async {
    final source = await openMemoryLedger('v9_source');
    addTearDown(source.dispose);
    await source.addWallet('Cash', 'Cash', 25000);
    final rows = await source.backupRows();
    // Simulate a schema 8 backup by removing v9 tables.
    final v8Rows = Map<String, Object?>.from(rows)
      ..remove('planner_tasks')
      ..remove('expense_templates')
      ..remove('notification_entries');

    final target = await openMemoryLedger('v9_target');
    addTearDown(target.dispose);
    await target.restoreRows(v8Rows, preferences: '{}');
    final snap = await target.snapshot();
    expect(snap.wallets.single['name'], 'Cash');
    expect(snap.wallets.single['balance'], 25000);
  });
}
