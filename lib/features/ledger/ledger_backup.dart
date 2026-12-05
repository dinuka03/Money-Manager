part of 'ledger.dart';

const _legacyBackupTables = [
  'wallets',
  'entries',
  'budgets',
  'savings_goals',
  'savings_movements',
  'custom_categories',
  'recurring_rules',
  'personal_lists',
  'refunds',
  'debts',
  'debt_repayments',
  'bills',
  'bill_payments',
  'receipts',
];
const _v7BackupTables = [..._legacyBackupTables, ..._extensionTables];
const _v8BackupTables = [..._v7BackupTables, ..._v8Tables];
const _backupTables = [..._v8BackupTables, ..._v9Tables];

extension LedgerBackup on Ledger {
  Future<void> _createBackupTables(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE backup_preferences (
      id INTEGER PRIMARY KEY CHECK(id = 1), payload TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE receipts (
      entry INTEGER PRIMARY KEY REFERENCES entries(id) ON DELETE CASCADE,
      image BLOB NOT NULL CHECK(length(image) BETWEEN 4 AND 650000)
    )''');
  }

  Future<Map<String, List<LedgerRow>>> backupRows() async =>
      (await _database).transaction((tx) async {
        final result = <String, List<LedgerRow>>{};
        for (final table in _backupTables) {
          final rows = await tx.query(table);
          result[table] = rows
              .map(
                (row) => {
                  for (final field in row.entries)
                    field.key: field.value is Uint8List
                        ? base64Encode(field.value! as Uint8List)
                        : field.value,
                },
              )
              .toList();
        }
        return result;
      });

  Future<void> restoreRows(
    Map<String, Object?> data, {
    required String preferences,
  }) async {
    final v6 =
        data.length == _legacyBackupTables.length &&
        _legacyBackupTables.every(data.containsKey);
    final v7 =
        data.length == _v7BackupTables.length &&
        _v7BackupTables.every(data.containsKey);
    final v8 =
        data.length == _v8BackupTables.length &&
        _v8BackupTables.every(data.containsKey);
    if (!v6 &&
        !v7 &&
        !v8 &&
        (data.length != _backupTables.length ||
            !_backupTables.every(data.containsKey))) {
      throw const FormatException('Backup tables do not match');
    }
    await (await _database).transaction((tx) async {
      final tables = <String, List<LedgerRow>>{};
      var total = 0;
      for (final table in _backupTables) {
        final missingInLegacy =
            (v6 &&
                (_extensionTables.contains(table) ||
                    _v8Tables.contains(table) ||
                    _v9Tables.contains(table))) ||
            (v7 && (_v8Tables.contains(table) || _v9Tables.contains(table))) ||
            (v8 && _v9Tables.contains(table));
        final source = missingInLegacy ? const [] : data[table];
        if (source is! List) {
          throw const FormatException('Invalid backup table');
        }
        total += source.length;
        if (total > 100000) throw const FormatException('Too many rows');
        final columns = await tx.rawQuery('PRAGMA table_info($table)');
        tables[table] = [for (final row in source) _backupRow(columns, row)];
      }
      final batch = tx.batch();
      for (final table in _backupTables.reversed) {
        batch.delete(table);
      }
      for (final table in _backupTables) {
        for (final row in tables[table]!) {
          batch.insert(table, row);
        }
      }
      await batch.commit(noResult: true);
      await _validateRestoredLedger(tx);
      await tx.insert('backup_preferences', {
        'id': 1,
        'payload': preferences,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<String?> pendingBackupPreferences() async {
    final rows = await (await _database).query('backup_preferences');
    return rows.singleOrNull?['payload'] as String?;
  }

  Future<void> clearBackupPreferences() async {
    await (await _database).delete('backup_preferences');
  }

  Future<Uint8List?> receipt(int entry) async {
    final rows = await (await _database).query(
      'receipts',
      columns: ['image'],
      where: 'entry = ?',
      whereArgs: [entry],
    );
    return rows.singleOrNull?['image'] as Uint8List?;
  }

  Future<void> saveReceipt(int entry, Uint8List image) async {
    if (!_jpeg(image)) throw const FormatException('Invalid receipt image');
    await (await _database).insert('receipts', {
      'entry': entry,
      'image': image,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

bool _jpeg(Uint8List bytes) =>
    bytes.length >= 4 &&
    bytes.length <= 650000 &&
    bytes[0] == 0xff &&
    bytes[1] == 0xd8 &&
    bytes[bytes.length - 2] == 0xff &&
    bytes.last == 0xd9;

LedgerRow _backupRow(List<LedgerRow> columns, Object? row) {
  if (row is! Map<String, Object?> || row.length != columns.length) {
    throw const FormatException('Invalid row');
  }
  final result = <String, Object?>{};
  for (final column in columns) {
    final name = column['name'] as String;
    if (!row.containsKey(name)) throw const FormatException('Missing field');
    final value = row[name];
    if (value == null && column['notnull'] == 0 && column['pk'] == 0) {
      result[name] = null;
      continue;
    }
    switch (column['type']) {
      case 'INTEGER' when value is int:
        result[name] = value;
      case 'TEXT' when value is String && value.length <= 16384:
        result[name] = value;
      case 'BLOB' when value is String && value.length <= 866668:
        final bytes = base64Decode(value);
        if (!_jpeg(bytes)) throw const FormatException('Invalid receipt image');
        result[name] = bytes;
      default:
        throw const FormatException('Invalid field');
    }
  }
  return result;
}

Future<void> _validateRestoredLedger(DatabaseExecutor db) async {
  final integrity = await db.rawQuery('PRAGMA quick_check');
  if (integrity.single.values.single != 'ok' ||
      (await db.rawQuery('PRAGMA foreign_key_check')).isNotEmpty) {
    throw const FormatException('Ledger integrity check failed');
  }
  final invalid = await db.rawQuery(
    '''SELECT 1 FROM refunds r JOIN entries e ON e.id = r.original
    WHERE e.kind <> 'expense' OR r.occurred < e.occurred
    UNION ALL SELECT 1 FROM entries e
    WHERE COALESCE((SELECT SUM(t.amount) FROM refunds t WHERE t.original = e.id AND ${_activeFinance('refund', 't')}), 0)
        + COALESCE((SELECT SUM(s.amount) FROM shared_expense_shares s WHERE s.original = e.id), 0) > e.amount
    UNION ALL SELECT 1 FROM debt_repayments r JOIN debts d ON d.id = r.debt
    WHERE r.occurred < d.occurred
    UNION ALL SELECT 1 FROM ($_debtBalances) WHERE principal_due < 0 OR interest_due < 0
    UNION ALL SELECT 1 FROM debt_interest_payments r JOIN debts d ON d.id = r.debt WHERE r.occurred < d.occurred
    UNION ALL SELECT 1 FROM shared_expense_shares s JOIN entries e ON e.id = s.original
    WHERE e.kind <> 'expense' OR (SELECT SUM(r.amount) FROM shared_expense_receipts r
        WHERE r.share = s.id AND ${_activeFinance('settlement', 'r')}) > s.amount
    UNION ALL SELECT 1 FROM shared_expense_receipts r JOIN shared_expense_shares s ON s.id = r.share
        JOIN entries e ON e.id = s.original WHERE r.occurred < e.occurred
    UNION ALL SELECT 1 FROM financial_reversals x
    WHERE NOT CASE x.kind WHEN 'refund' THEN EXISTS (SELECT 1 FROM refunds WHERE id = x.record)
        WHEN 'principal' THEN EXISTS (SELECT 1 FROM debt_repayments WHERE id = x.record)
        WHEN 'interest' THEN EXISTS (SELECT 1 FROM debt_interest_payments WHERE id = x.record)
        WHEN 'settlement' THEN EXISTS (SELECT 1 FROM shared_expense_receipts WHERE id = x.record)
        ELSE 0 END
    UNION ALL SELECT 1 FROM savings_movements GROUP BY goal HAVING SUM(amount) < 0
    UNION ALL SELECT 1 FROM bill_payments p JOIN entries e ON e.id = p.entry
    WHERE e.kind <> 'expense'
    UNION ALL SELECT 1 FROM entry_reversals x
    WHERE EXISTS (SELECT 1 FROM refunds r WHERE r.original = x.entry AND ${_activeFinance('refund', 'r')})
       OR EXISTS (SELECT 1 FROM shared_expense_shares s WHERE s.original = x.entry)
    UNION ALL SELECT 1 FROM bill_payment_archive a
    WHERE NOT EXISTS (SELECT 1 FROM entry_reversals x WHERE x.entry = a.entry)
       OR EXISTS (SELECT 1 FROM bill_payments p WHERE p.entry = a.entry)
    LIMIT 1''',
  );
  if (invalid.isNotEmpty) throw const FormatException('Invalid linked amounts');
}
