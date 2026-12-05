import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_l10n.dart';
import '../ledger/ledger.dart';
import 'reminder_bridge.dart';

class RemindersPage extends ConsumerStatefulWidget {
  const RemindersPage({super.key});

  @override
  ConsumerState<RemindersPage> createState() => _RemindersPageState();
}

class _RemindersPageState extends ConsumerState<RemindersPage>
    with WidgetsBindingObserver {
  bool saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) ref.invalidate(remindersProvider);
  }

  Future<void> call(String method, [Object? values]) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await reminderChannel.invokeMethod<void>(method, values);
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Android could not update reminders.')),
        );
      }
    } finally {
      if (mounted) {
        ref.invalidate(remindersProvider);
        setState(() => saving = false);
      }
    }
  }

  Future<void> edit([Map<Object?, Object?>? row]) async {
    final values = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => _ReminderForm(row: row),
    );
    if (values != null && mounted) await call('save', values);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppL10n.of(context);
    final wallets = ref.watch(snapshotProvider).valueOrNull?.wallets ?? [];
    return Scaffold(
      appBar: AppBar(title: Text(s.reminders)),
      body: ref
          .watch(remindersProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(remindersProvider),
                child: Text(s.retry),
              ),
            ),
            data: (data) {
              final quick = data['quick'] == true;
              final hidden = data['hideAmounts'] != false;
              final canNotify = data['notifications'] == true;
              final exact = data['exact'] == true;
              final rows = (data['reminders'] as List? ?? [])
                  .cast<Map<Object?, Object?>>();
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  ListTile(
                    title: Text(
                      s.t('Android notifications', 'Android දැනුම්දීම්'),
                    ),
                    subtitle: Text(
                      canNotify
                          ? s.t('Allowed', 'අවසර ඇත')
                          : s.t(
                              'Allow notifications to receive reminders',
                              'සිහිකැඳවීම් ලබා ගැනීමට දැනුම්දීම්වලට අවසර දෙන්න',
                            ),
                    ),
                    trailing: TextButton(
                      onPressed: saving ? null : () => call('notifications'),
                      child: Text(s.t('Manage', 'කළමනාකරණය')),
                    ),
                  ),
                  if (!exact)
                    ListTile(
                      title: Text(s.t('Precise timing', 'නිවැරදි වේලාව')),
                      subtitle: Text(
                        s.t(
                          'Android may delay reminders without alarm access.',
                          'එලාම් අවසරය නැතිව Android සිහිකැඳවීම් ප්‍රමාද කළ හැක.',
                        ),
                      ),
                      trailing: TextButton(
                        onPressed: saving ? null : () => call('exact'),
                        child: Text(s.t('Manage', 'කළමනාකරණය')),
                      ),
                    ),
                  SwitchListTile(
                    title: Text(
                      s.t(
                        'Quick access notification',
                        'ඉක්මන් ප්‍රවේශ දැනුම්දීම',
                      ),
                    ),
                    value: quick,
                    onChanged: saving
                        ? null
                        : (enabled) => call('quick', {
                            'enabled': enabled,
                            'hideAmounts': hidden,
                          }),
                  ),
                  SwitchListTile(
                    title: Text(
                      s.t(
                        'Hide amounts in notifications',
                        'දැනුම්දීම්වල මුදල් අගයන් සඟවන්න',
                      ),
                    ),
                    subtitle: Text(
                      s.t(
                        'Applies to quick access and the daily summary.',
                        'ඉක්මන් ප්‍රවේශයට සහ දෛනික සාරාංශයට අදාළ වේ.',
                      ),
                    ),
                    value: hidden,
                    onChanged: saving
                        ? null
                        : (hide) => call('quick', {
                            'enabled': quick,
                            'hideAmounts': hide,
                          }),
                  ),
                  DropdownButtonFormField<int>(
                    initialValue: data['snoozeMinutes'] as int? ?? 10,
                    decoration: InputDecoration(
                      labelText: s.t('Snooze duration', 'කල් දැමීමේ කාලය'),
                    ),
                    items: [
                      for (final minutes in [5, 10, 15, 30])
                        DropdownMenuItem(
                          value: minutes,
                          child: Text(
                            s.t('$minutes minutes', 'මිනිත්තු $minutes'),
                          ),
                        ),
                    ],
                    onChanged: saving
                        ? null
                        : (minutes) => call('snooze', {'minutes': minutes}),
                  ),
                  if (wallets.isNotEmpty)
                    DropdownButtonFormField<int>(
                      initialValue:
                          wallets.any(
                            (w) =>
                                w['id'] == (data['defaultMealWallet'] as int?),
                          )
                          ? data['defaultMealWallet'] as int
                          : -1,
                      decoration: InputDecoration(
                        labelText: s.t(
                          'Default meal wallet',
                          'පෙරනිමි ආහාර පසුම්බිය',
                        ),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: -1,
                          child: Text(
                            s.t('First available wallet', 'පළමු පසුම්බිය'),
                          ),
                        ),
                        for (final w in wallets)
                          DropdownMenuItem(
                            value: w['id'] as int,
                            child: Text(w['name'] as String),
                          ),
                      ],
                      onChanged: saving
                          ? null
                          : (id) => call('setDefaultMealWallet', id ?? -1),
                    ),
                  const Divider(),
                  FilledButton.icon(
                    onPressed: saving ? null : () => edit(),
                    icon: const Icon(Icons.add_alarm),
                    label: Text(s.t('New reminder', 'නව සිහිකැඳවීම')),
                  ),
                  for (final row in rows)
                    ListTile(
                      title: Text(row['title'] as String),
                      subtitle: Text(
                        '${TimeOfDay(hour: (row['minute'] as int) ~/ 60, minute: (row['minute'] as int) % 60).format(context)} · ${(row['days'] as int) == 127 ? s.periodLabel('daily') : s.t('Selected days', 'තෝරාගත් දින')}',
                      ),
                      onTap: saving ? null : () => edit(row),
                      trailing: Switch(
                        value: row['enabled'] == true,
                        onChanged: saving
                            ? null
                            : (enabled) =>
                                  call('save', {...row, 'enabled': enabled}),
                      ),
                    ),
                ],
              );
            },
          ),
    );
  }
}

class _ReminderForm extends StatefulWidget {
  const _ReminderForm({this.row});

  final Map<Object?, Object?>? row;

  @override
  State<_ReminderForm> createState() => _ReminderFormState();
}

class _ReminderFormState extends State<_ReminderForm> {
  final form = GlobalKey<FormState>();
  late String title = widget.row?['title'] as String? ?? '';
  late int minute = widget.row?['minute'] as int? ?? 540;
  late int days = widget.row?['days'] as int? ?? 127;
  late bool sound = widget.row?['sound'] != false;
  late bool vibration = widget.row?['vibration'] != false;

  @override
  Widget build(BuildContext context) {
    final s = AppL10n.of(context);
    final weekdays = MaterialLocalizations.of(context).narrowWeekdays;
    final time = TimeOfDay(hour: minute ~/ 60, minute: minute % 60);
    return AlertDialog(
      title: Text(
        widget.row == null
            ? s.t('New reminder', 'නව සිහිකැඳවීම')
            : s.t('Edit reminder', 'සිහිකැඳවීම සංස්කරණය'),
      ),
      scrollable: true,
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: title,
              decoration: InputDecoration(labelText: s.t('Name', 'නම')),
              maxLength: 60,
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? s.enterName : null,
              onSaved: (value) => title = value!.trim(),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: time,
                );
                if (picked != null && mounted) {
                  setState(() => minute = picked.hour * 60 + picked.minute);
                }
              },
              icon: const Icon(Icons.schedule),
              label: Text(time.format(context)),
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final (index, label)
                    in (s.si
                            ? [...weekdays.skip(1), weekdays.first]
                            : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'])
                        .indexed)
                  FilterChip(
                    label: Text(label),
                    selected: (days & (1 << index)) != 0,
                    onSelected: (_) => setState(() => days ^= 1 << index),
                  ),
              ],
            ),
            SwitchListTile(
              title: Text(s.t('Sound', 'ශබ්දය')),
              value: sound,
              onChanged: (value) => setState(() => sound = value),
            ),
            SwitchListTile(
              title: Text(s.t('Vibration', 'කම්පනය')),
              value: vibration,
              onChanged: (value) => setState(() => vibration = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: days == 0
              ? null
              : () {
                  if (!form.currentState!.validate()) return;
                  form.currentState!.save();
                  Navigator.pop(context, {
                    'id': widget.row?['id'] ?? 0,
                    'title': title,
                    'minute': minute,
                    'days': days,
                    'enabled': widget.row?['enabled'] != false,
                    'sound': sound,
                    'vibration': vibration,
                  });
                },
          child: Text(s.save),
        ),
      ],
    );
  }
}
