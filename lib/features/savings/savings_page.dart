import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/ledger.dart';
import '../ledger/money.dart';
import '../l10n/app_l10n.dart';

final _goals = FutureProvider.autoDispose(
  (ref) => ref.watch(ledgerProvider).savingsGoals(),
);

class SavingsPage extends ConsumerWidget {
  const SavingsPage({super.key});

  Future<void> _plan(
    BuildContext context,
    WidgetRef ref,
    LedgerRow goal,
  ) async {
    final ledger = ref.read(ledgerProvider);
    final wallets = (await ledger.snapshot()).wallets;
    if (!context.mounted) return;
    final s = AppL10n.of(context);
    var date = DateTime.tryParse(goal['target_date'] as String? ?? '');
    var wallet = goal['wallet'] as int?;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(goal['title'] as String),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                initialValue: wallet,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: s.t('Reserve in wallet', 'පසුම්බියේ වෙන් කරන්න'),
                ),
                items: [
                  DropdownMenuItem(
                    child: Text(
                      s.t('No linked wallet', 'සම්බන්ධ පසුම්බියක් නැත'),
                    ),
                  ),
                  for (final row in wallets)
                    DropdownMenuItem(
                      value: row['id'] as int,
                      child: Text(row['name'] as String),
                    ),
                ],
                onChanged: (value) => wallet = value,
              ),
              TextButton(
                onPressed: () async {
                  final selected = await showDatePicker(
                    context: context,
                    initialDate: date ?? DateTime.now(),
                    firstDate: DateTime(1900),
                    lastDate: DateTime(2100, 12, 31),
                  );
                  if (context.mounted && selected != null) {
                    update(() => date = selected);
                  }
                },
                child: Text(
                  date == null
                      ? s.t('Set target date', 'ඉලක්ක දිනය සකසන්න')
                      : financialDay(date!),
                ),
              ),
              if (date != null)
                TextButton(
                  onPressed: () => update(() => date = null),
                  child: Text(s.t('Clear date', 'දිනය ඉවත් කරන්න')),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
    if (accepted != true || !context.mounted) return;
    try {
      await ledger.updateSavingsGoalMeta(
        goal['id'] as int,
        targetDate: date == null ? null : financialDay(date!),
        wallet: wallet,
      );
      if (context.mounted) ref.invalidate(_goals);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(s.couldNotSave)));
      }
    }
  }

  Future<void> _report(
    BuildContext context,
    WidgetRef ref, {
    LedgerRow? goal,
  }) async {
    final ledger = ref.read(ledgerProvider);
    try {
      final rows = goal == null
          ? await ledger.savingsMonthly(DateTime.now())
          : await ledger.savingsHistory(goal['id'] as int);
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(
            goal == null ? 'Savings by month' : goal['title'] as String,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (rows.isEmpty) const Text('No savings movements yet.'),
              for (final row in rows)
                if (goal == null)
                  ListTile(
                    title: Text(
                      '${row['month']} · ${lkr(row['net'] as int)} net',
                    ),
                    subtitle: Text(
                      '${lkr(row['contributed'] as int)} contributed\n${lkr(row['withdrawn'] as int)} withdrawn',
                    ),
                  )
                else
                  ListTile(
                    title: Text(lkr(row['amount'] as int)),
                    subtitle: Text(
                      financialDay(
                        DateTime.fromMillisecondsSinceEpoch(
                          row['occurred'] as int,
                        ),
                      ),
                    ),
                  ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not load the savings report.')),
        );
      }
    }
  }

  Future<void> edit(
    BuildContext context,
    WidgetRef ref, {
    LedgerRow? row,
    bool withdraw = false,
  }) async {
    final draft = await showDialog<(String, int)>(
      context: context,
      builder: (_) => _SavingsForm(goal: row == null, withdraw: withdraw),
    );
    if (draft == null || !context.mounted) return;
    try {
      final ledger = ref.read(ledgerProvider);
      if (row == null) {
        await ledger.createSavingsGoal(draft.$1, draft.$2);
      } else {
        await ledger.moveSavings(
          row['id'] as int,
          withdraw ? -draft.$2 : draft.$2,
        );
      }
      if (context.mounted) ref.invalidate(_goals);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              withdraw
                  ? 'Could not withdraw. Check the saved amount.'
                  : 'Could not save. Please retry.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppL10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.savings)),
      body: ref
          .watch(_goals)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(_goals),
                child: const Text('Could not load savings. Retry'),
              ),
            ),
            data: (rows) => ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: rows.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Track how much you have set aside. Wallet balances stay the same.',
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: () => edit(context, ref),
                        icon: const Icon(Icons.add),
                        label: Text(s.newGoal),
                      ),
                      TextButton(
                        onPressed: () => _report(context, ref),
                        child: const Text('Six-month savings report'),
                      ),
                    ],
                  );
                }
                final row = rows[index - 1];
                final target = row['target'] as int;
                final saved = row['saved'] as int;
                        final pct =
                            ((saved * 100) / target).clamp(0, 100).round();
                        final remaining = (target - saved).clamp(0, maxMinor);
                        final targetDt = row['target_date'] != null
                            ? DateTime.tryParse(row['target_date'] as String)
                            : null;
                        final daysLeft = targetDt?.difference(
                          DateTime(
                            DateTime.now().year,
                            DateTime.now().month,
                            DateTime.now().day,
                          ),
                        ).inDays;
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        row['title'] as String,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                    ),
                                    Text(
                                      '$pct%',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge,
                                    ),
                                  ],
                                ),
                                Text(
                                  '${lkr(saved)} of ${lkr(target)} · '
                                  '${lkr(remaining)} ${s.t('left', 'ඉතිරි')}',
                                ),
                                if (row['target_date'] != null)
                                  Text(
                                    daysLeft != null &&
                                            daysLeft > 0 &&
                                            remaining > 0
                                        ? s.t(
                                            "Target ${row['target_date']} ($daysLeft d · ${lkr((remaining + daysLeft - 1) ~/ daysLeft)}/day)",
                                            "ඉලක්කය ${row['target_date']} (දින $daysLeft · දිනකට ${lkr((remaining + daysLeft - 1) ~/ daysLeft)})",
                                          )
                                        : s.t(
                                            "Target date ${row['target_date']}",
                                            "ඉලක්ක දිනය ${row['target_date']}",
                                          ),
                                  ),
                        if (row['wallet_name'] != null)
                          Text(
                            s.t(
                              "${lkr(saved)} reserved in ${row['wallet_name']}",
                              "${row['wallet_name']} හි ${lkr(saved)} වෙන් කර ඇත",
                            ),
                          ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: (saved / target).clamp(0.0, 1.0).toDouble(),
                          semanticsLabel: 'Goal progress',
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            TextButton(
                              onPressed: () => edit(context, ref, row: row),
                              child: Text(s.contribute),
                            ),
                            TextButton(
                              onPressed: saved == 0
                                  ? null
                                  : () => edit(
                                      context,
                                      ref,
                                      row: row,
                                      withdraw: true,
                                    ),
                              child: Text(s.withdraw),
                            ),
                            TextButton(
                              onPressed: () => _report(context, ref, goal: row),
                              child: const Text('Recent movements'),
                            ),
                            TextButton(
                              onPressed: () => _plan(context, ref, row),
                              child: Text(s.t('Goal plan', 'ඉලක්ක සැලැස්ම')),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
    );
  }
}

class _SavingsForm extends StatefulWidget {
  const _SavingsForm({required this.goal, required this.withdraw});

  final bool goal;
  final bool withdraw;

  @override
  State<_SavingsForm> createState() => _SavingsFormState();
}

class _SavingsFormState extends State<_SavingsForm> {
  final form = GlobalKey<FormState>();
  String title = '';
  int amount = 0;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.goal
          ? 'New savings goal'
          : widget.withdraw
          ? 'Withdraw savings'
          : 'Contribute to savings',
    ),
    scrollable: true,
    content: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.goal)
            TextFormField(
              maxLength: 60,
              decoration: const InputDecoration(labelText: 'Goal name'),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Enter a name' : null,
              onSaved: (value) => title = value!.trim(),
            ),
          TextFormField(
            decoration: InputDecoration(
              labelText: widget.goal ? 'Target (Rs.)' : 'Amount (Rs.)',
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (value) => (parseMinor(value ?? '') ?? 0) <= 0
                ? 'Enter a positive amount'
                : null,
            onSaved: (value) => amount = parseMinor(value!)!,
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
        onPressed: () {
          if (!form.currentState!.validate()) return;
          form.currentState!.save();
          Navigator.pop(context, (title, amount));
        },
        child: const Text('Save'),
      ),
    ],
  );
}
