import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_l10n.dart';
import '../ledger/ledger.dart';
import '../reminders/reminder_bridge.dart';
import 'security_page.dart';

class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key, required this.prefs, required this.onRestored});
  final SharedPreferences prefs;
  final VoidCallback onRestored;

  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  bool _busy = false;
  bool _pending = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _run(null);
  }

  Future<void> _apply(Object? settings, Object? reminders) async {
    final values = validateBackupSettings(settings);
    await protectedFiles.invokeMethod<void>('restoreReminders', reminders);
    final saved = await Future.wait([
      widget.prefs.setInt('mode', values['mode'] as int),
      widget.prefs.setInt('accent', values['accent'] as int),
      widget.prefs.setInt('lang', (values['lang'] as int?) ?? 0),
      widget.prefs.setBool('reduced', values['reduced'] as bool),
      widget.prefs.setBool('hidden', values['hidden'] as bool),
    ]);
    if (saved.contains(false)) throw StateError('Settings write failed');
    if (mounted) {
      ref.invalidate(snapshotProvider);
      ref.invalidate(remindersProvider);
      widget.onRestored();
    }
  }

  Future<void> _run(bool? export, {bool recover = false}) async {
    if (_busy) return;
    final ledger = ref.read(ledgerProvider);
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final pending = await ledger.pendingBackupPreferences();
      if (!mounted) return;
      setState(() => _pending = pending != null);
      if (recover && pending != null) {
        final staged = jsonDecode(pending) as Map<String, Object?>;
        await _apply(staged['settings'], staged['reminders']);
        await ledger.clearBackupPreferences();
        if (mounted) {
          setState(() {
            _pending = false;
            _message = 'Restore completed.';
          });
        }
        return;
      }
      if (export == null || pending != null) return;
      final password = await showDialog<String>(
        context: context,
        builder: (_) => _PassphraseDialog(confirm: export),
      );
      if (password == null || !mounted) return;
      if (export) {
        final settings = {
          'mode': widget.prefs.getInt('mode') ?? 0,
          'accent': widget.prefs.getInt('accent') ?? 0,
          'lang': widget.prefs.getInt('lang') ?? 0,
          'reduced': widget.prefs.getBool('reduced') ?? false,
          'hidden': widget.prefs.getBool('hidden') ?? false,
        };
        final doc = jsonEncode({
          'format': 3,
          'settings': settings,
          'reminders': await protectedFiles.invokeMethod<String>('reminders'),
          'ledger': await ledger.backupRows(),
        });
        final saved = await protectedFiles.invokeMethod<bool>('backup', {
          'password': password,
          'payload': doc,
        });
        if (mounted && saved == true) {
          setState(() => _message = 'Encrypted backup saved.');
        }
        return;
      }
      final doc = await protectedFiles.invokeMethod<String>('restore', {
        'password': password,
      });
      if (doc == null || !mounted) return;
      final data = jsonDecode(doc) as Map<String, Object?>;
      if ((data['format'] != 1 && data['format'] != 2 && data['format'] != 3) ||
          data['reminders'] is! String ||
          data['ledger'] is! Map<String, Object?>) {
        throw const FormatException('Unsupported backup');
      }
      final settings = validateBackupSettings(data['settings']);
      final reminders = data['reminders'] as String;
      await protectedFiles.invokeMethod<void>('validateReminders', reminders);
      if (!mounted) return;
      final replace = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Replace current MoneyTrack data?'),
          content: const Text(
            'This replaces financial records, receipt photos, app settings and reminders with the contents of this backup.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Replace'),
            ),
          ],
        ),
      );
      if (replace != true || !mounted) return;
      await ledger.restoreRows(
        data['ledger'] as Map<String, Object?>,
        preferences: jsonEncode({'settings': settings, 'reminders': reminders}),
      );
      if (mounted) {
        setState(() => _pending = true);
        ref.invalidate(snapshotProvider);
      }
      await _apply(settings, reminders);
      await ledger.clearBackupPreferences();
      if (mounted) {
        setState(() {
          _pending = false;
          _message = 'Restore completed.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = _pending
              ? 'Records were restored. Choose Finish restore to apply settings and reminders.'
              : 'The backup operation failed. Check the file, passphrase, and available storage.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Encrypted backup')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Back up records, wallets, settings, reminders and receipt photos. Keep the passphrase in a safe place.',
          ),
          const SizedBox(height: 16),
          if (_message != null) Text(_message!),
          if (_busy) const LinearProgressIndicator(),
          if (_pending)
            FilledButton(
              onPressed: _busy ? null : () => _run(null, recover: true),
              child: const Text('Finish restore'),
            )
          else ...[
            FilledButton(
              onPressed: _busy ? null : () => _run(true),
              child: const Text('Create encrypted backup'),
            ),
            OutlinedButton(
              onPressed: _busy ? null : () => _run(false),
              child: const Text('Restore from backup'),
            ),
          ],
        ],
      ),
    ),
  );
}

Map<String, Object?> validateBackupSettings(Object? values) {
  if (values is! Map<String, Object?> ||
      (values.length != 4 &&
          (values.length != 5 || !values.containsKey('lang')))) {
    throw const FormatException('Invalid settings');
  }
  for (final key in ['mode', 'accent', if (values.containsKey('lang')) 'lang']) {
    final value = values[key];
    if (value is! int || value < 0 || value > 2) {
      throw const FormatException('Invalid setting');
    }
  }
  if (values['reduced'] is! bool || values['hidden'] is! bool) {
    throw const FormatException('Invalid setting');
  }
  return values;
}

class _PassphraseDialog extends StatefulWidget {
  const _PassphraseDialog({required this.confirm});
  final bool confirm;

  @override
  State<_PassphraseDialog> createState() => _PassphraseDialogState();
}

class _PassphraseDialogState extends State<_PassphraseDialog> {
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  bool _invalid = false;

  @override
  void dispose() {
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget field(TextEditingController controller, String name) => TextField(
      controller: controller,
      obscureText: true,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(labelText: name),
    );
    return AlertDialog(
      scrollable: true,
      title: const Text('Backup passphrase'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          field(_password, 'Passphrase'),
          if (widget.confirm) field(_repeat, 'Confirm passphrase'),
          if (_invalid)
            const Text(
              'Enter 12–256 characters and confirm the same passphrase when creating a backup.',
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final value = _password.text;
            if (value.length < 12 ||
                value.length > 256 ||
                (widget.confirm && value != _repeat.text)) {
              setState(() => _invalid = true);
            } else {
              _password.clear();
              _repeat.clear();
              Navigator.pop(context, value);
            }
          },
          child: const Text('Continue'),
        ),
      ],
    );
  }
}
