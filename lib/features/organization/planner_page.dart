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
  );
});

class PlannerPage extends ConsumerWidget {
  const PlannerPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppL10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('Daily planner', 'දෛනික සැලසුම'))),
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
                Text(
                  s.t(
                    'Due within seven days or overdue',
                    'දින හතක් තුළ ගෙවිය යුතු හෝ ප්‍රමාද වූ',
                  ),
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
