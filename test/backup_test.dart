import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/ledger/ledger.dart';
import 'package:moneytrack/features/security/backup_page.dart';
import 'package:moneytrack/features/security/security_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Ledger ledger;
  final receipt = Uint8List.fromList([255, 216, 0, 255, 217]);

  setUp(() {
    ledger = Ledger(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    addTearDown(ledger.dispose);
  });

  Future<LedgerRow> populate(Ledger store) async {
    await store.addWallet('Cash', 'Cash', 2000);
    final wallet = (await store.snapshot()).wallets.single['id'] as int;
    await store.saveEntry(
      kind: EntryKind.expense,
      wallet: wallet,
      amount: 350,
      category: 'Food and Drinks',
      note: '',
      date: DateTime.now(),
    );
    return (await store.history()).single;
  }

  test(
    'encrypted payload data round-trips ledger, receipt and settings journal',
    () async {
      final row = await populate(ledger);
      final id = row['id'] as int;
      await ledger.saveReceipt(id, receipt);
      final backup =
          jsonDecode(jsonEncode(await ledger.backupRows()))
              as Map<String, Object?>;
      final removedPhoto = await ledger.delete(row);
      expect(await ledger.receipt(id), isNull);
      await ledger.restore(row, receipt: removedPhoto);
      expect(await ledger.receipt(id), receipt);
      await ledger.delete(row);
      await ledger.restoreRows(backup, preferences: '{"format":1}');
      expect(await ledger.history(), [row]);
      expect(await ledger.receipt(id), receipt);
      expect((await ledger.snapshot()).wallets.single['balance'], 1650);
      expect(await ledger.pendingBackupPreferences(), '{"format":1}');
      await ledger.clearBackupPreferences();
      expect(await ledger.pendingBackupPreferences(), isNull);
    },
  );

  test(
    'bad foreign key rolls back restore without replacing any data',
    () async {
      final row = await populate(ledger);
      final backup = await ledger.backupRows();
      final modified = {
        ...backup,
        'entries': [
          {...backup['entries']!.single, 'wallet': 90909},
        ],
      };
      await expectLater(
        ledger.restoreRows(modified, preferences: '{}'),
        throwsA(isA<DatabaseException>()),
      );
      expect(await ledger.history(), [row]);
      expect(await ledger.pendingBackupPreferences(), isNull);
    },
  );

  test(
    'wallet editing preserves wallet balance and transaction references',
    () async {
      final row = await populate(ledger);
      final id = row['wallet'] as int;
      await ledger.editWallet(id, ' Daily account ', 'Bank');
      final wallet = (await ledger.snapshot()).wallets.single;
      expect(wallet['name'], 'Daily account');
      expect(wallet['type'], 'Bank');
      expect(wallet['balance'], 1650);
      expect(await ledger.history(), [row]);
    },
  );

  test(
    'schema 5 upgrade preserves existing rows and enables receipts',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'moneytrack_backup_test_',
      );
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/ledger.db';
      final previous = Ledger(factory: databaseFactoryFfi, path: path);
      final row = await populate(previous);
      await previous.dispose();
      final raw = await databaseFactoryFfi.openDatabase(path);
      for (final table in [
        'notification_entries',
        'expense_templates',
        'planner_tasks',
        'bill_payment_archive',
        'savings_goal_meta',
        'split_group_entries',
        'split_groups',
        'entry_reversals',
        'financial_reversals',
        'shared_expense_receipts',
        'shared_expense_shares',
        'debt_interest_payments',
        'debt_interest_terms',
        'archived_categories',
      ]) {
        await raw.execute('DROP TABLE $table');
      }
      await raw.execute('DROP TABLE receipts');
      await raw.execute('DROP TABLE backup_preferences');
      await raw.setVersion(5);
      await raw.close();
      final migrated = Ledger(factory: databaseFactoryFfi, path: path);
      addTearDown(migrated.dispose);
      expect(await migrated.history(), [row]);
      await migrated.saveReceipt(row['id'] as int, receipt);
      expect(await migrated.receipt(row['id'] as int), receipt);
    },
  );

  test(
    'Build 7 backup format restores wallet rows and receipt photos',
    () async {
      final row = await populate(ledger);
      final id = row['id'] as int;
      await ledger.saveReceipt(id, receipt);
      final legacy = await ledger.backupRows();
      for (final table in [
        'notification_entries',
        'expense_templates',
        'planner_tasks',
        'bill_payment_archive',
        'savings_goal_meta',
        'split_group_entries',
        'split_groups',
        'entry_reversals',
        'financial_reversals',
        'shared_expense_receipts',
        'shared_expense_shares',
        'debt_interest_payments',
        'debt_interest_terms',
        'archived_categories',
      ]) {
        legacy.remove(table);
      }
      await ledger.delete(row);
      await ledger.restoreRows(legacy, preferences: '{}');
      expect(await ledger.history(), [row]);
      expect(await ledger.receipt(id), receipt);
    },
  );

  test('settings and PIN input validation reject malformed values', () {
    expect(validPin('012345'), isTrue);
    expect(validPin('12345'), isFalse);
    expect(validPin('123456a'), isFalse);
    final settings = {'mode': 2, 'accent': 0, 'reduced': true, 'hidden': false};
    expect(validateBackupSettings(settings), settings);
    expect(
      () => validateBackupSettings({...settings, 'mode': 3}),
      throwsFormatException,
    );
    expect(
      () => validateBackupSettings({...settings, 'hidden': 1}),
      throwsFormatException,
    );
  });
}
