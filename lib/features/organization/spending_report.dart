import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/ledger.dart';
import '../ledger/money.dart';
import 'spending_calendar.dart';

final _report = FutureProvider.autoDispose.family(
  (ref, DateTimeRange range) =>
      ref.watch(ledgerProvider).spendingReport(range.start, range.end),
);

class SpendingReport extends ConsumerStatefulWidget {
  const SpendingReport({super.key});

  @override
  ConsumerState<SpendingReport> createState() => _SpendingReportState();
}

class _SpendingReportState extends ConsumerState<SpendingReport> {
  late DateTimeRange range = _thisMonth();
  bool calendar = false;

  DateTimeRange _thisMonth() {
    final now = DateTime.now();
    return DateTimeRange(start: DateTime(now.year, now.month), end: now);
  }

  @override
  Widget build(BuildContext context) {
    final format = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Spending report')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.date_range),
                  label: Text(
                    '${format.formatShortDate(range.start)} – ${format.formatShortDate(range.end)}',
                  ),
                  onPressed: () async {
                    final picked = await showDateRangePicker(
                      context: context,
                      initialDateRange: range,
                      firstDate: DateTime(1900),
                      lastDate: DateTime.now(),
                    );
                    if (picked != null && mounted) {
                      setState(() => range = picked);
                    }
                  },
                ),
                FilterChip(
                  label: const Text('Calendar and daily spending'),
                  selected: calendar,
                  onSelected: (value) => setState(() => calendar = value),
                ),
              ],
            ),
          ),
          Expanded(
            child: ref
                .watch(_report(range))
                .when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => Center(
                    child: TextButton(
                      onPressed: () => ref.invalidate(_report(range)),
                      child: const Text('Could not load report. Retry'),
                    ),
                  ),
                  data: (data) {
                    final rows = calendar ? data.days : data.categories;
                    final showGrid =
                        calendar &&
                        range.start.year == range.end.year &&
                        range.start.month == range.end.month;
                    final headerCount = showGrid ? 2 : 1;
                    return ListView.builder(
                      itemCount: rows.length + headerCount,
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return Card(
                            child: ListTile(
                              title: Text('Expenses ${lkr(data.expense)}'),
                              subtitle: Text(
                                'Income ${lkr(data.income)} · Net ${lkr(data.income - data.expense)}',
                              ),
                            ),
                          );
                        }
                        if (showGrid && index == 1) {
                          return SpendingCalendar(
                            range: range,
                            totals: {
                              for (final row in data.days)
                                DateTime.parse(row['day'] as String):
                                    row['total'] as int,
                            },
                          );
                        }
                        final row = rows[index - headerCount];
                        final label = calendar
                            ? format.formatMediumDate(
                                DateTime.parse(row['day'] as String),
                              )
                            : row['category'] as String;
                        return ListTile(
                          title: Text(label),
                          trailing: Text(lkr(row['total'] as int)),
                        );
                      },
                    );
                  },
                ),
          ),
        ],
      ),
    );
  }
}
