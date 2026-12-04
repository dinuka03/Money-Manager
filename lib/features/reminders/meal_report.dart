import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/history_page.dart';
import '../ledger/ledger.dart';
import '../ledger/money.dart';

final _mealTotals = FutureProvider.autoDispose.family<List<LedgerRow>, int?>(
  (ref, wallet) => ref
      .watch(ledgerProvider)
      .mealTotals(DateTime.now(), allFood: true, wallet: wallet),
);

class MealReport extends ConsumerStatefulWidget {
  const MealReport({super.key, required this.wallets});

  final List<LedgerRow> wallets;

  @override
  ConsumerState<MealReport> createState() => _MealReportState();
}

class _MealReportState extends ConsumerState<MealReport> {
  int? wallet;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Food and meal spending')),
    body: ref
        .watch(_mealTotals(wallet))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(_mealTotals(wallet)),
              child: const Text('Could not load the report. Retry'),
            ),
          ),
          data: (rows) {
            final totals = {for (final row in rows) row['category']: row};
            final categories = {
              ...trackedMeals,
              for (final row in rows) row['category'] as String,
            };
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                DropdownButtonFormField<int>(
                  initialValue: wallet,
                  decoration: const InputDecoration(labelText: 'Wallet'),
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem(child: Text('All wallets')),
                    for (final row in widget.wallets)
                      DropdownMenuItem(
                        value: row['id'] as int,
                        child: Text(row['name'] as String),
                      ),
                  ],
                  onChanged: (value) => setState(() => wallet = value),
                ),
                ListTile(
                  title: const Text('Total food spending this month'),
                  subtitle: Text(
                    lkr(
                      rows.fold<int>(
                        0,
                        (sum, row) => sum + (row['month'] as int),
                      ),
                    ),
                  ),
                ),
                for (final category in categories)
                  Card(
                    child: ListTile(
                      title: Text(category.split(' / ').last),
                      subtitle: Text(
                        'Today ${lkr(totals[category]?['today'] as int? ?? 0)}\n'
                        'This week ${lkr(totals[category]?['week'] as int? ?? 0)}\n'
                        'This month ${lkr(totals[category]?['month'] as int? ?? 0)}',
                      ),
                    ),
                  ),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) =>
                          HistoryPage(wallets: widget.wallets, mealsOnly: true),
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
