import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/history_page.dart';
import '../ledger/ledger.dart';
import '../ledger/money.dart';

final _mealTotals = FutureProvider.autoDispose(
  (ref) => ref.watch(ledgerProvider).mealTotals(DateTime.now()),
);

class MealReport extends ConsumerWidget {
  const MealReport({super.key, required this.wallets});

  final List<LedgerRow> wallets;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Meal expense report')),
    body: ref
        .watch(_mealTotals)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(_mealTotals),
              child: const Text('Could not load the report. Retry'),
            ),
          ),
          data: (rows) {
            final totals = {for (final row in rows) row['category']: row};
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final category in trackedMeals)
                  Card(
                    child: ListTile(
                      title: Text(category.split(' / ').last),
                      subtitle: Text(
                        'This week ${lkr(totals[category]?['week'] as int? ?? 0)}\n'
                        'This month ${lkr(totals[category]?['month'] as int? ?? 0)}',
                      ),
                    ),
                  ),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) =>
                          HistoryPage(wallets: wallets, mealsOnly: true),
                    ),
                  ),
                  child: const Text('Meal expense history'),
                ),
              ],
            );
          },
        ),
  );
}
