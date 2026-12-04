import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/ledger.dart';
import '../ledger/money.dart';
import 'spending_calendar.dart';

final _report = FutureProvider.autoDispose.family(
  (ref, ({DateTimeRange range, int? wallet}) filter) => ref
      .watch(ledgerProvider)
      .spendingReport(
        filter.range.start,
        filter.range.end,
        wallet: filter.wallet,
      ),
);

class SpendingReport extends ConsumerStatefulWidget {
  const SpendingReport({super.key, this.wallets = const []});

  final List<LedgerRow> wallets;

  @override
  ConsumerState<SpendingReport> createState() => _SpendingReportState();
}

class _SpendingReportState extends ConsumerState<SpendingReport> {
  late DateTimeRange range = _thisMonth();
  bool calendar = false;
  int? wallet;
  bool exporting = false;

  Future<void> export(
    String kind,
    ({
      List<LedgerRow> categories,
      List<LedgerRow> days,
      int income,
      int expense,
    })
    data,
  ) async {
    setState(() => exporting = true);
    final walletName =
        widget.wallets
            .where((row) => row['id'] == wallet)
            .firstOrNull?['name'] ??
        'All wallets';
    try {
      await const MethodChannel(
        'moneytrack/report-export',
      ).invokeMethod<bool>('export', {
        'format': kind,
        'rows': [
          {
            'label':
                '${financialDay(range.start)} to ${financialDay(range.end)} · $walletName',
          },
          {'label': 'Income', 'amount': data.income},
          {'label': 'Net expenses', 'amount': data.expense},
          {'label': 'Net income', 'amount': data.income - data.expense},
          {'label': 'Expense categories'},
          for (final row in data.categories)
            {'label': row['category'], 'amount': row['total']},
          {'label': 'Daily net expenses'},
          for (final row in data.days)
            {'label': row['day'], 'amount': row['total']},
        ],
      });
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not export this report. Try a shorter range or another destination.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  DateTimeRange _thisMonth() {
    final now = DateTime.now();
    return DateTimeRange(start: DateTime(now.year, now.month), end: now);
  }

  @override
  Widget build(BuildContext context) {
    final format = MaterialLocalizations.of(context);
    final filter = (range: range, wallet: wallet);
    final report = ref.watch(_report(filter));
    final available = report.valueOrNull;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Spending report'),
        actions: [
          if (Platform.isAndroid && available != null)
            PopupMenuButton<String>(
              tooltip: 'Export report',
              enabled: !exporting,
              icon: const Icon(Icons.download_outlined),
              onSelected: (kind) => export(kind, available),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'pdf', child: Text('PDF')),
                PopupMenuItem(value: 'xlsx', child: Text('Excel (.xlsx)')),
              ],
            ),
        ],
      ),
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
                if (widget.wallets.isNotEmpty)
                  DropdownButton<int>(
                    value: wallet,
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
              ],
            ),
          ),
          Expanded(
            child: report.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Center(
                child: TextButton(
                  onPressed: () => ref.invalidate(_report(filter)),
                  child: const Text('Could not load report. Retry'),
                ),
              ),
              data: (data) {
                final rows = calendar ? data.days : data.categories;
                final top = data.categories
                    .where((row) => (row['total'] as int) > 0)
                    .firstOrNull;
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
                            'Income ${lkr(data.income)} · Net ${lkr(data.income - data.expense)}'
                            '${top == null ? '' : '\nHighest net expense category: ${top['category']} (${lkr(top['total'] as int)})'}',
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
