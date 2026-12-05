import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/ledger.dart';
import '../ledger/money.dart';
import '../l10n/app_l10n.dart';
import '../reminders/reminder_bridge.dart';
import 'budget.dart';

final _usageProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(ledgerProvider).budgets(DateTime.now()),
);
final _summaryProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(ledgerProvider).monthlyBudgetSummary(DateTime.now()),
);
final _alertsProvider = FutureProvider.autoDispose(
  (ref) => reminderChannel.invokeMethod<bool>('budgetAlertsEnabled'),
);

class BudgetsPage extends ConsumerWidget {
  const BudgetsPage({super.key});

  Future<void> _mutate(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function(Ledger) modify,
  ) async {
    try {
      final ledger = ref.read(ledgerProvider);
      await modify(ledger);
      if (context.mounted) ref.invalidate(_usageProvider);
      await syncBudgetAlerts(ledger, DateTime.now());
      await refreshQuickNotification();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save the budget. Try again.'),
          ),
        );
      }
    }
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, [
    BudgetUsage? original,
  ]) async {
    final custom = await ref.read(ledgerProvider).customCategories();
    if (!context.mounted) return;
    final draft = await showDialog<(BudgetPeriod, String, int)>(
      context: context,
      builder: (_) => _BudgetForm(
        original: original,
        categories: {
          ...expenseCategories,
          for (final row in custom)
            if (row['kind'] == 'expense') row['name'] as String,
          if (original != null && original.category.isNotEmpty)
            original.category,
        },
      ),
    );
    if (draft == null || !context.mounted) return;
    await _mutate(
      context,
      ref,
      (store) => store.saveBudget(draft.$1, draft.$2, draft.$3),
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    BudgetUsage budget,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this budget?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await _mutate(context, ref, (store) => store.deleteBudget(budget));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppL10n.of(context);
    final usage = ref.watch(_usageProvider);
    final summary = ref.watch(_summaryProvider).valueOrNull;
    final alerts = Platform.isAndroid
        ? ref.watch(_alertsProvider).valueOrNull
        : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.budgets),
        actions: [
          IconButton(
            onPressed: () => _edit(context, ref),
            tooltip: s.setSpendingLimit,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: usage.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(_usageProvider),
            child: const Text('Could not load budgets. Retry'),
          ),
        ),
        data: (items) => ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: items.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                children: [
                  if (summary != null)
                    Card(
                      child: ListTile(
                        title: Text(s.monthlyComparison),
                        subtitle: Text(
                          '${s.thisMonth} ${lkr(summary.currentSpent)}\n'
                          '${s.lastMonth} ${lkr(summary.previousSpent)}\n'
                          '${s.noSpendDays} ${summary.noSpendDays}/${summary.elapsedDays}',
                        ),
                      ),
                    ),
                  if (alerts != null)
                    SwitchListTile(
                      title: Text(s.budgetNotifications),
                      subtitle: Text(
                        s.t(
                          'Alerts use Android notification permission. Amounts stay private.',
                          'ඇඟවීම් සඳහා Android දැනුම්දීම් අවසරය අවශ්‍යය. මුදල් අගයන් පෙන්වන්නේ නැත.',
                        ),
                      ),
                      value: alerts,
                      onChanged: (enabled) async {
                        final ledger = ref.read(ledgerProvider);
                        try {
                          await reminderChannel.invokeMethod<void>(
                            'setBudgetAlerts',
                            enabled,
                          );
                          await syncBudgetAlerts(ledger, DateTime.now());
                          if (context.mounted) ref.invalidate(_alertsProvider);
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(s.couldNotSave)),
                            );
                          }
                        }
                      },
                    ),
                  if (items.isEmpty)
                    Text(
                      s.t(
                        'Set a daily, weekly or monthly spending limit.',
                        'දෛනික, සතිපතා හෝ මාසික වියදම් සීමාවක් සකසන්න.',
                      ),
                    ),
                ],
              );
            }
            final item = items[index - 1];
            final remaining = item.remaining;
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${s.periodLabel(item.period.name)} · ${item.category.isEmpty ? s.t('All expenses', 'සියලු වියදම්') : s.category(item.category)}',
                      ),
                      subtitle: Text(
                        '${lkr(item.spent)} spent of ${lkr(item.limit)}',
                      ),
                      onTap: () => _edit(context, ref, item),
                      trailing: IconButton(
                        onPressed: () => _delete(context, ref, item),
                        tooltip: 'Remove budget',
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ),
                    LinearProgressIndicator(
                      value: (item.spent / item.limit)
                          .clamp(0.0, 1.0)
                          .toDouble(),
                      semanticsLabel: 'Budget usage',
                    ),
                    const SizedBox(height: 8),
                    Text(
                      remaining >= 0
                          ? '${lkr(remaining)} remaining'
                          : '${lkr(-remaining)} over budget',
                    ),
                    if (item.reached)
                      Text(s.budgetReached)
                    else if (item.nearLimit)
                      Text(s.budgetNear),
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

class _BudgetForm extends StatefulWidget {
  const _BudgetForm({this.original, required this.categories});
  final BudgetUsage? original;
  final Set<String> categories;

  @override
  State<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends State<_BudgetForm> {
  final form = GlobalKey<FormState>();
  late BudgetPeriod period = widget.original?.period ?? BudgetPeriod.monthly;
  late String category = widget.original?.category ?? '';
  int amount = 0;

  @override
  Widget build(BuildContext context) {
    final s = AppL10n.of(context);
    return AlertDialog(
      title: Text(s.setSpendingLimit),
      content: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<BudgetPeriod>(
                initialValue: period,
                decoration: InputDecoration(labelText: s.t('Period', 'කාලය')),
                items: [
                  for (final value in BudgetPeriod.values)
                    DropdownMenuItem(
                      value: value,
                      child: Text(s.periodLabel(value.name)),
                    ),
                ],
                onChanged: widget.original == null
                    ? (value) => period = value!
                    : null,
              ),
              DropdownButtonFormField<String>(
                initialValue: category,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: s.t('Category', 'ප්‍රවර්ගය'),
                ),
                items: [
                  DropdownMenuItem(
                    value: '',
                    child: Text(s.t('All expenses', 'සියලු වියදම්')),
                  ),
                  for (final value in widget.categories)
                    DropdownMenuItem(
                      value: value,
                      child: Text(
                        s.category(value),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: widget.original == null
                    ? (value) => category = value!
                    : null,
              ),
              TextFormField(
                initialValue: widget.original == null
                    ? null
                    : minorInput(widget.original!.limit),
                decoration: const InputDecoration(labelText: 'Limit (LKR)'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: (value) => (parseMinor(value ?? '') ?? 0) <= 0
                    ? s.enterPositiveAmount
                    : null,
                onSaved: (value) => amount = parseMinor(value!)!,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (!form.currentState!.validate()) return;
            form.currentState!.save();
            Navigator.pop(context, (period, category, amount));
          },
          child: Text(s.save),
        ),
      ],
    );
  }
}
