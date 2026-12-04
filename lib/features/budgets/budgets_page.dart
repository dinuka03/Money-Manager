import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/ledger.dart';
import '../ledger/money.dart';
import '../reminders/reminder_bridge.dart';
import 'budget.dart';

final _usageProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(ledgerProvider).budgets(DateTime.now()),
);

class BudgetsPage extends ConsumerWidget {
  const BudgetsPage({super.key});

  Future<void> _mutate(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function(Ledger) modify,
  ) async {
    try {
      await modify(ref.read(ledgerProvider));
      if (context.mounted) ref.invalidate(_usageProvider);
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
    final draft = await showDialog<(BudgetPeriod, String, int)>(
      context: context,
      builder: (_) => _BudgetForm(original: original),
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
    final usage = ref.watch(_usageProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Budgets'),
        actions: [
          IconButton(
            onPressed: () => _edit(context, ref),
            tooltip: 'Set spending limit',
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
        data: (items) => items.isEmpty
            ? const Center(
                child: Text('Set a daily, weekly or monthly spending limit.'),
              )
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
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
                              '${_label(item.period)} · ${item.category.isEmpty ? 'All expenses' : item.category}',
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
                            const Text('Spending limit reached')
                          else if (item.nearLimit)
                            const Text('At least 80% of this budget is used'),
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

String _label(BudgetPeriod period) => switch (period) {
  BudgetPeriod.daily => 'Daily',
  BudgetPeriod.weekly => 'Weekly',
  BudgetPeriod.monthly => 'Monthly',
};

class _BudgetForm extends StatefulWidget {
  const _BudgetForm({this.original});
  final BudgetUsage? original;

  @override
  State<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends State<_BudgetForm> {
  final form = GlobalKey<FormState>();
  late BudgetPeriod period = widget.original?.period ?? BudgetPeriod.monthly;
  late String category = widget.original?.category ?? '';
  int amount = 0;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Set spending limit'),
    content: Form(
      key: form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<BudgetPeriod>(
              initialValue: period,
              decoration: const InputDecoration(labelText: 'Period'),
              items: [
                for (final value in BudgetPeriod.values)
                  DropdownMenuItem(value: value, child: Text(_label(value))),
              ],
              onChanged: widget.original == null
                  ? (value) => period = value!
                  : null,
            ),
            DropdownButtonFormField<String>(
              initialValue: category,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                const DropdownMenuItem(value: '', child: Text('All expenses')),
                for (final value in expenseCategories)
                  DropdownMenuItem(
                    value: value,
                    child: Text(value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: widget.original == null
                  ? (value) => category = value!
                  : null,
            ),
            TextFormField(
              initialValue: widget.original == null
                  ? null
                  : lkr(widget.original!.limit).substring(4),
              decoration: const InputDecoration(labelText: 'Limit (LKR)'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (value) => (parseMinor(value ?? '') ?? 0) <= 0
                  ? 'Enter a positive amount'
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
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (!form.currentState!.validate()) return;
          form.currentState!.save();
          Navigator.pop(context, (period, category, amount));
        },
        child: const Text('Set limit'),
      ),
    ],
  );
}
