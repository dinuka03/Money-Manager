import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/ledger.dart';
import '../ledger/money.dart';

final _goals = FutureProvider.autoDispose(
  (ref) => ref.watch(ledgerProvider).savingsGoals(),
);

class SavingsPage extends ConsumerWidget {
  const SavingsPage({super.key});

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
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Savings')),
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
                      label: const Text('New goal'),
                    ),
                  ],
                );
              }
              final row = rows[index - 1];
              final target = row['target'] as int;
              final saved = row['saved'] as int;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row['title'] as String,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text('${lkr(saved)} of ${lkr(target)}'),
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
                            child: const Text('Contribute'),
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
                            child: const Text('Withdraw'),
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
