import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_l10n.dart';
import '../ledger/ledger.dart';
import '../ledger/money.dart';

final _plan = FutureProvider.autoDispose((ref) async {
  final ledger = ref.watch(ledgerProvider);
  final now = DateTime.now();
  final horizon = financialDay(DateTime(now.year, now.month, now.day + 7));
  final bills = await ledger.bills();
  final goals = await ledger.savingsGoals();
  final budget = await ledger.monthlyBudgetSummary(now);
  final tasks = await ledger.plannerTasks();
  return (
    bills: bills
        .where(
          (row) =>
              row['active'] == 1 &&
              (row['next_due'] as String).compareTo(horizon) <= 0,
        )
        .toList(),
    goals: goals
        .where(
          (row) =>
              row['target_date'] != null &&
              (row['saved'] as int) < (row['target'] as int) &&
              (row['target_date'] as String).compareTo(horizon) <= 0,
        )
        .toList(),
    budget: budget,
    tasks: tasks,
  );
});

class PlannerPage extends ConsumerWidget {
  const PlannerPage({super.key});

  Future<void> _editTask(
    BuildContext context,
    WidgetRef ref, [
    LedgerRow? existing,
  ]) async {
    final s = AppL10n.of(context);
    final form = GlobalKey<FormState>();
    var title = existing?['title'] as String? ?? '';
    var dueDay =
        existing?['due_day'] as String? ?? financialDay(DateTime.now());
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: Text(
            existing == null
                ? s.t('New planner task', 'නව සැලසුම් කාර්යය')
                : s.t('Edit task', 'කාර්යය සංස්කරණය'),
          ),
          content: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: title,
                  maxLength: 100,
                  decoration: InputDecoration(
                    labelText: s.t('Task', 'කාර්යය'),
                  ),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? s.enterName : null,
                  onSaved: (v) => title = v!.trim(),
                ),
                OutlinedButton(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: DateTime.tryParse(dueDay) ?? DateTime.now(),
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) {
                      refresh(() => dueDay = financialDay(picked));
                    }
                  },
                  child: Text('${s.targetDate}: $dueDay'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () {
                if (!form.currentState!.validate()) return;
                form.currentState!.save();
                Navigator.pop(context, true);
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !context.mounted) return;
    await ref
        .read(ledgerProvider)
        .savePlannerTask(
          id: existing?['id'] as int?,
          title: title,
          dueDay: dueDay,
        );
    if (context.mounted) ref.invalidate(_plan);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppL10n.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('Daily planner', 'දෛනික සැලසුම')),
        actions: [
          IconButton(
            tooltip: s.t('Add task', 'කාර්යයක් එක් කරන්න'),
            icon: const Icon(Icons.add),
            onPressed: () => _editTask(context, ref),
          ),
        ],
      ),
      body: ref
          .watch(_plan)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(_plan),
                child: Text(s.retry),
              ),
            ),
            data: (plan) => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                ListTile(
                  title: Text(s.noSpendDays),
                  subtitle: Text(
                    '${plan.budget.noSpendDays}/${plan.budget.elapsedDays}',
                  ),
                ),
                const Divider(),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.t('Planner tasks', 'සැලසුම් කාර්යයන්'),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _editTask(context, ref),
                      icon: const Icon(Icons.add),
                      label: Text(s.t('Add task', 'එක් කරන්න')),
                    ),
                  ],
                ),
                if (plan.tasks.isEmpty)
                  ListTile(
                    title: Text(
                      s.t(
                        'No planner tasks yet.',
                        'තවම සැලසුම් කාර්යයන් නොමැත.',
                      ),
                    ),
                  ),
                for (final task in plan.tasks)
                  CheckboxListTile(
                    value: task['done'] == 1,
                    title: Text(
                      task['title'] as String,
                      style: task['done'] == 1
                          ? const TextStyle(
                              decoration: TextDecoration.lineThrough,
                            )
                          : null,
                    ),
                    subtitle: Text(task['due_day'] as String),
                    secondary: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: s.t('Edit task', 'සංස්කරණය'),
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => _editTask(context, ref, task),
                        ),
                        IconButton(
                          tooltip: s.delete,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            await ref
                                .read(ledgerProvider)
                                .deletePlannerTask(task['id'] as int);
                            ref.invalidate(_plan);
                          },
                        ),
                      ],
                    ),
                    onChanged: (done) async {
                      await ref
                          .read(ledgerProvider)
                          .togglePlannerTask(task['id'] as int, done == true);
                      ref.invalidate(_plan);
                    },
                  ),
                const Divider(),
                Text(
                  s.t(
                    'Due within seven days or overdue',
                    'දින හතක් තුළ ගෙවිය යුතු හෝ ප්‍රමාද වූ',
                  ),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (plan.bills.isEmpty && plan.goals.isEmpty)
                  ListTile(
                    title: Text(
                      s.t(
                        'No bills or savings targets due.',
                        'ගෙවිය යුතු බිල්පත් හෝ ඉතුරුම් ඉලක්ක නැත.',
                      ),
                    ),
                  ),
                for (final row in plan.bills)
                  ListTile(
                    title: Text(row['title'] as String),
                    subtitle: Text(
                      "${row['next_due']} · ${lkr(row['amount'] as int)}",
                    ),
                  ),
                for (final row in plan.goals)
                  ListTile(
                    title: Text(row['title'] as String),
                    subtitle: Text(
                      "${row['target_date']} · ${lkr((row['target'] as int) - (row['saved'] as int))}",
                    ),
                  ),
              ],
            ),
          ),
    );
  }
}
