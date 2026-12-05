import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/ledger.dart';
import '../ledger/money.dart';
import '../l10n/app_l10n.dart';
import '../reminders/meal_report.dart';
import '../savings/savings_page.dart';
import 'report_charts.dart';
import 'spending_calendar.dart';

final reportProvider = FutureProvider.autoDispose.family((
  ref,
  ({DateTimeRange range, int? wallet}) filter,
) {
  ref.watch(snapshotProvider);
  return ref
      .watch(ledgerProvider)
      .spendingReport(
        filter.range.start,
        filter.range.end,
        wallet: filter.wallet,
      );
});

class SpendingReport extends ConsumerStatefulWidget {
  const SpendingReport({
    super.key,
    this.wallets = const [],
    this.embedded = false,
  });

  final List<LedgerRow> wallets;
  final bool embedded;

  @override
  ConsumerState<SpendingReport> createState() => _SpendingReportState();
}

final planningDatesProvider = FutureProvider.autoDispose((ref) async {
  final ledger = ref.watch(ledgerProvider);
  ref.watch(snapshotProvider);
  final bills = await ledger.bills();
  final goals = await ledger.savingsGoals();
  return [
    for (final row in bills)
      if (row['active'] == 1)
        (
          date: DateTime.parse(row['next_due'] as String),
          wallet: row['wallet'],
        ),
    for (final row in goals)
      if (row['target_date'] != null &&
          (row['saved'] as int) < (row['target'] as int))
        (
          date: DateTime.parse(row['target_date'] as String),
          wallet: row['wallet'],
        ),
  ];
});

class _SpendingReportState extends ConsumerState<SpendingReport> {
  late DateTimeRange range = _period(2);
  late DateTime month = DateTime(range.start.year, range.start.month);
  DateTime? selected;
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
    final exportedRange = calendar ? monthRange : range;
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
                '${financialDay(exportedRange.start)} to ${financialDay(exportedRange.end)} · $walletName',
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

  DateTimeRange _period(int kind) {
    final now = DateTime.now();
    final start = switch (kind) {
      0 => DateUtils.dateOnly(now),
      1 => DateTime(now.year, now.month, now.day - now.weekday + 1),
      2 => DateTime(now.year, now.month),
      _ => DateTime(now.year),
    };
    return DateTimeRange(start: start, end: now);
  }

  DateTimeRange get monthRange => DateTimeRange(
    start: month,
    end: DateTime(month.year, month.month + 1, 0),
  );

  void changeRange(DateTimeRange value) => setState(() {
    range = value;
    month = DateTime(value.end.year, value.end.month);
    selected = null;
  });

  void openActivity(DateTimeRange selection, {String? category}) {
    final ledger = ref.read(ledgerProvider);
    final query = ledger.reportActivity(
      selection.start,
      selection.end,
      wallet: wallet,
      category: category,
    );
    final format = MaterialLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: 0.72,
        child: SafeArea(
          child: FutureBuilder<List<LedgerRow>>(
            future: query,
            builder: (context, result) {
              if (result.hasError) {
                return const Center(child: Text('Could not load activity'));
              }
              if (!result.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final rows = result.data!;
              return ListView.builder(
                itemCount: rows.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return ListTile(
                      title: Text(
                        category ?? format.formatFullDate(selection.start),
                      ),
                      subtitle: Text(
                        rows.isEmpty
                            ? 'No activity'
                            : 'Up to 100 latest activity records',
                      ),
                    );
                  }
                  final row = rows[index - 1];
                  return ListTile(
                    title: Text(row['category'] as String),
                    subtitle: Text('${row['kind']} · ${row['wallet_name']}'),
                    trailing: Text(lkr(row['amount'] as int)),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final format = MaterialLocalizations.of(context);
    final s = AppL10n.of(context);
    final filter = (range: calendar ? monthRange : range, wallet: wallet);
    final report = ref.watch(reportProvider(filter));
    final available = report.valueOrNull;
    return Scaffold(
      appBar: widget.embedded ? null : AppBar(title: Text(s.spendingReport)),
      body: report.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(reportProvider(filter)),
            child: Text(s.retry),
          ),
        ),
        data: (data) {
          final days = {
            for (final row in data.days)
              DateTime.parse(row['day'] as String): row,
          };
          final active =
              selected ??
              (DateUtils.isSameMonth(month, DateTime.now())
                  ? DateUtils.dateOnly(DateTime.now())
                  : month);
          final day = days[active];
          final due = calendar
              ? ref.watch(planningDatesProvider).valueOrNull
              : null;
          return ListView(
            key: PageStorageKey(
              calendar ? 'moneytrack-calendar' : 'moneytrack-reports',
            ),
            padding: const EdgeInsets.all(12),
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (!calendar)
                    for (final (index, label) in [
                      'Daily',
                      'Weekly',
                      'Monthly',
                      'Yearly',
                    ].indexed)
                      ChoiceChip(
                        label: Text(label),
                        showCheckmark: false,
                        selected:
                            DateUtils.isSameDay(
                              range.start,
                              _period(index).start,
                            ) &&
                            DateUtils.isSameDay(range.end, _period(index).end),
                        onSelected: (_) => changeRange(_period(index)),
                      ),
                  if (!calendar)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.date_range_outlined),
                      label: Text(
                        'Custom · ${format.formatShortDate(range.start)} – ${format.formatShortDate(range.end)}',
                      ),
                      onPressed: () async {
                        final picked = await showDateRangePicker(
                          context: context,
                          initialDateRange: range,
                          firstDate: DateTime(1900),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null && mounted) {
                          changeRange(picked);
                        }
                      },
                    ),
                  FilterChip(
                    label: Text(s.spendingCalendar),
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
              if (calendar) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      tooltip: 'Previous month',
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => setState(() {
                        month = DateTime(month.year, month.month - 1);
                        selected = null;
                      }),
                    ),
                    IconButton(
                      tooltip: 'Next month',
                      icon: const Icon(Icons.chevron_right),
                      onPressed: () => setState(() {
                        month = DateTime(month.year, month.month + 1);
                        selected = null;
                      }),
                    ),
                  ],
                ),
                SpendingCalendar(
                  range: monthRange,
                  totals: {
                    for (final row in days.entries)
                      row.key: row.value['total'] as int,
                  },
                  income: {
                    for (final row in days.entries)
                      row.key: row.value['income'] as int,
                  },
                  due: {
                    for (final item in due ?? [])
                      if (wallet == null || wallet == item.wallet) item.date,
                  },
                  selected: active,
                  onSelected: (value) => setState(() => selected = value),
                ),
                Card(
                  child: ListTile(
                    title: Text(format.formatFullDate(active)),
                    subtitle: Text(
                      _totals(
                        day?['income'] as int? ?? 0,
                        day?['total'] as int? ?? 0,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () =>
                        openActivity(DateTimeRange(start: active, end: active)),
                  ),
                ),
              ] else ...[
                Card(
                  child: ListTile(
                    title: Text('Net ${lkr(data.income - data.expense)}'),
                    subtitle: Text(
                      'Income ${lkr(data.income)} · Expenses ${lkr(data.expense)}',
                    ),
                  ),
                ),
                ActivityBars(
                  key: ValueKey(filter),
                  buckets: reportBuckets(range, data.days),
                ),
                CategoryDonut(
                  rows: data.categories,
                  open: (category) => openActivity(range, category: category),
                ),
                ListTile(
                  leading: const Icon(Icons.restaurant_outlined),
                  title: Text(s.mealReport),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => MealReport(wallets: widget.wallets),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.savings_outlined),
                  title: Text(s.savings),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(builder: (_) => const SavingsPage()),
                  ),
                ),
              ],
              if (Platform.isAndroid && available != null)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final (kind, label) in [
                      ('pdf', 'PDF'),
                      ('xlsx', 'Excel'),
                    ])
                      OutlinedButton.icon(
                        icon: const Icon(Icons.download_outlined),
                        label: Text(label),
                        onPressed: exporting
                            ? null
                            : () => export(kind, available),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }

  String _totals(int income, int expense) =>
      'Income ${lkr(income)} · Expenses ${lkr(expense)} · Net ${lkr(income - expense)}';
}
