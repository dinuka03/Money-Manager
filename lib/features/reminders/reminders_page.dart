import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Reminders')),
    body: ref
        .watch(remindersProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(remindersProvider),
              child: const Text('Could not load reminders. Retry'),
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
                  title: const Text('Android notifications'),
                  subtitle: Text(
                    canNotify
                        ? 'Allowed'
                        : 'Allow notifications to receive reminders',
                  ),
                  trailing: TextButton(
                    onPressed: saving ? null : () => call('notifications'),
                    child: const Text('Manage'),
                  ),
                ),
                if (!exact)
                  ListTile(
                    title: const Text('Precise timing'),
                    subtitle: const Text(
                      'Android may delay reminders without alarm access.',
                    ),
                    trailing: TextButton(
                      onPressed: saving ? null : () => call('exact'),
                      child: const Text('Manage'),
                    ),
                  ),
                SwitchListTile(
                  title: const Text('Quick access notification'),
                  value: quick,
                  onChanged: saving
                      ? null
                      : (enabled) => call('quick', {
                          'enabled': enabled,
                          'hideAmounts': hidden,
                        }),
                ),
                SwitchListTile(
                  title: const Text('Hide amounts in notifications'),
                  subtitle: const Text(
                    'Applies to quick access and the daily summary.',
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
                  decoration: const InputDecoration(
                    labelText: 'Snooze duration',
                  ),
                  items: [
                    for (final minutes in [5, 10, 15, 30])
                      DropdownMenuItem(
                        value: minutes,
                        child: Text('$minutes minutes'),
                      ),
                  ],
                  onChanged: saving
                      ? null
                      : (minutes) => call('snooze', {'minutes': minutes}),
                ),
                const Divider(),
                FilledButton.icon(
                  onPressed: saving ? null : () => edit(),
                  icon: const Icon(Icons.add_alarm),
                  label: const Text('New reminder'),
                ),
                for (final row in rows)
                  ListTile(
                    title: Text(row['title'] as String),
                    subtitle: Text(
                      '${TimeOfDay(hour: (row['minute'] as int) ~/ 60, minute: (row['minute'] as int) % 60).format(context)} · ${(row['days'] as int) == 127 ? 'Daily' : 'Selected days'}',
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
    final time = TimeOfDay(hour: minute ~/ 60, minute: minute % 60);
    return AlertDialog(
      title: Text(widget.row == null ? 'New reminder' : 'Edit reminder'),
      scrollable: true,
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: title,
              decoration: const InputDecoration(labelText: 'Name'),
              maxLength: 60,
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Enter a name' : null,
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
                for (final (index, label) in [
                  'Mon',
                  'Tue',
                  'Wed',
                  'Thu',
                  'Fri',
                  'Sat',
                  'Sun',
                ].indexed)
                  FilterChip(
                    label: Text(label),
                    selected: (days & (1 << index)) != 0,
                    onSelected: (_) => setState(() => days ^= 1 << index),
                  ),
              ],
            ),
            SwitchListTile(
              title: const Text('Sound'),
              value: sound,
              onChanged: (value) => setState(() => sound = value),
            ),
            SwitchListTile(
              title: const Text('Vibration'),
              value: vibration,
              onChanged: (value) => setState(() => vibration = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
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
          child: const Text('Save'),
        ),
      ],
    );
  }
}
