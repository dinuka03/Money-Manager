import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../finance/finance_page.dart';
import '../l10n/app_l10n.dart';

import 'ledger.dart';
import 'money.dart';

class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({
    super.key,
    required this.wallets,
    this.mealsOnly = false,
    this.initialWallet,
  });

  final List<LedgerRow> wallets;
  final bool mealsOnly;
  final int? initialWallet;

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  final search = TextEditingController();
  final rows = <LedgerRow>[];
  EntryKind? kind;
  late int? wallet = widget.initialWallet;
  DateTimeRange? range;
  String appliedSearch = '';
  bool loading = false;
  bool failed = false;
  bool hasMore = false;

  @override
  void initState() {
    super.initState();
    load(reset: true);
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> load({bool reset = false}) async {
    if (loading) return;
    setState(() {
      loading = true;
      failed = false;
      if (reset) {
        rows.clear();
        hasMore = false;
        appliedSearch = search.text;
      }
    });
    final last = rows.lastOrNull;
    final start = range?.start;
    final end = range?.end;
    try {
      final page = await ref
          .read(ledgerProvider)
          .history(
            before: last == null
                ? null
                : (occurred: last['occurred'] as int, id: last['id'] as int),
            kind: kind,
            wallet: wallet,
            from: start,
            until: end == null
                ? null
                : DateTime(end.year, end.month, end.day + 1),
            search: appliedSearch,
            mealsOnly: widget.mealsOnly,
          );
      if (!mounted) return;
      setState(() {
        rows.addAll(page.take(entryPageSize));
        hasMore = page.length > entryPageSize;
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: range,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (!mounted || picked == null) return;
    setState(() => range = picked);
    await load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppL10n.of(context);
    final dateFormat = MaterialLocalizations.of(context);
    final names = {for (final row in widget.wallets) row['id']: row['name']};
    final dates = range;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.mealsOnly
              ? s.t('Meal expense history', 'ආහාර වියදම් ඉතිහාසය')
              : s.t('Transaction history', 'ගනුදෙනු ඉතිහාසය'),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: search,
              maxLength: 120,
              decoration: InputDecoration(
                labelText: s.t(
                  'Search category or note',
                  'ප්‍රවර්ගය හෝ සටහන සොයන්න',
                ),
                counterText: '',
                suffixIcon: IconButton(
                  tooltip: s.search,
                  onPressed: loading ? null : () => load(reset: true),
                  icon: const Icon(Icons.search),
                ),
              ),
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => load(reset: true),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                if (!widget.mealsOnly)
                  DropdownButton<EntryKind>(
                    value: kind,
                    items: [
                      DropdownMenuItem(
                        child: Text(s.t('All types', 'සියලු වර්ග')),
                      ),
                      for (final value in EntryKind.values)
                        DropdownMenuItem(
                          value: value,
                          child: Text(s.entryKindLabel(value.name)),
                        ),
                    ],
                    onChanged: loading
                        ? null
                        : (value) {
                            setState(() => kind = value);
                            load(reset: true);
                          },
                  ),
                const SizedBox(width: 16),
                DropdownButton<int>(
                  value: wallet,
                  items: [
                    DropdownMenuItem(
                      child: Text(s.t('All wallets', 'සියලු පසුම්බි')),
                    ),
                    for (final row in widget.wallets)
                      DropdownMenuItem(
                        value: row['id'] as int,
                        child: Text(row['name'] as String),
                      ),
                  ],
                  onChanged: loading
                      ? null
                      : (value) {
                          setState(() => wallet = value);
                          load(reset: true);
                        },
                ),
                const SizedBox(width: 16),
                OutlinedButton(
                  onPressed: loading ? null : pickRange,
                  child: Text(
                    dates == null
                        ? s.t('All dates', 'සියලු දින')
                        : '${dateFormat.formatShortDate(dates.start)} – '
                              '${dateFormat.formatShortDate(dates.end)}',
                  ),
                ),
                if (dates != null)
                  IconButton(
                    tooltip: s.t('Clear date range', 'දින පරාසය මකන්න'),
                    onPressed: loading
                        ? null
                        : () {
                            setState(() => range = null);
                            load(reset: true);
                          },
                    icon: const Icon(Icons.clear),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: rows.length + 1,
              itemBuilder: (context, index) {
                if (index == rows.length) {
                  if (loading) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (failed || hasMore) {
                    return OutlinedButton(
                      onPressed: () => load(),
                      child: Text(
                        failed
                            ? s.t(
                                'Retry loading history',
                                'ඉතිහාසය නැවත පූරණය කරන්න',
                              )
                            : s.t('Load more', 'තවත් පූරණය කරන්න'),
                      ),
                    );
                  }
                  return rows.isEmpty
                      ? Center(
                          child: Text(
                            s.t(
                              'No matching transactions',
                              'ගැලපෙන ගනුදෙනු නොමැත',
                            ),
                          ),
                        )
                      : const SizedBox.shrink();
                }
                final row = rows[index];
                final date = DateTime.fromMillisecondsSinceEpoch(
                  row['occurred'] as int,
                );
                final source = names[row['wallet']];
                final target = names[row['target']];
                final note = row['note'] as String;
                final detail = [
                  dateFormat.formatMediumDate(date),
                  if (source != null)
                    target == null ? source.toString() : '$source → $target',
                  if (note.isNotEmpty) note,
                  if (row['reversed_at'] != null) s.reversed,
                ].join(' · ');
                return Card(
                  child: ListTile(
                    title: Text(s.category(row['category'] as String)),
                    subtitle: Text(detail),
                    trailing: Text(lkr(row['amount'] as int)),
                    onTap: row['kind'] == 'expense'
                        ? () async {
                            await Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => RefundPage(expense: row),
                              ),
                            );
                            if (mounted) load(reset: true);
                          }
                        : null,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
