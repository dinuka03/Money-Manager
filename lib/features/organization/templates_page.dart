import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_l10n.dart';
import '../ledger/ledger.dart';
import '../ledger/money.dart';

final _templatesProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(ledgerProvider).expenseTemplates(),
);

class TemplatesPage extends ConsumerWidget {
  const TemplatesPage({super.key, required this.wallets});

  final List<LedgerRow> wallets;

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, [
    LedgerRow? existing,
  ]) async {
    final s = AppL10n.of(context);
    if (wallets.isEmpty) return;
    final custom = await ref.read(ledgerProvider).customCategories();
    if (!context.mounted) return;
    final categories = [
      ...expenseCategories,
      for (final row in custom)
        if (row['kind'] == 'expense') row['name'] as String,
    ];
    final form = GlobalKey<FormState>();
    var title = existing?['title'] as String? ?? '';
    var wallet =
        existing?['wallet'] as int? ?? (wallets.first['id'] as int);
    var category = existing?['category'] as String? ?? categories.first;
    var amount = existing?['amount'] as int? ?? 0;
    var note = existing?['note'] as String? ?? '';
    if (!categories.contains(category)) category = categories.first;
    if (!wallets.any((w) => w['id'] == wallet)) {
      wallet = wallets.first['id'] as int;
    }

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          existing == null
              ? s.t('New expense template', 'නව වියදම් අච්චුව')
              : s.t('Edit template', 'අච්චුව සංස්කරණය'),
        ),
        scrollable: true,
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: title,
                maxLength: 80,
                decoration: InputDecoration(
                  labelText: s.t('Template name', 'අච්චුවේ නම'),
                ),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? s.enterName : null,
                onSaved: (v) => title = v!.trim(),
              ),
              DropdownButtonFormField<int>(
                initialValue: wallet,
                decoration: InputDecoration(
                  labelText: s.t('Wallet', 'පසුම්බිය'),
                ),
                items: [
                  for (final w in wallets)
                    DropdownMenuItem(
                      value: w['id'] as int,
                      child: Text(w['name'] as String),
                    ),
                ],
                onChanged: (v) => wallet = v!,
              ),
              DropdownButtonFormField<String>(
                initialValue: category,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: s.t('Category', 'ප්‍රවර්ගය'),
                ),
                items: [
                  for (final c in categories)
                    DropdownMenuItem(
                      value: c,
                      child: Text(
                        s.category(c),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => category = v!,
              ),
              TextFormField(
                initialValue: existing == null ? null : minorInput(amount),
                decoration: InputDecoration(
                  labelText: s.t('Amount (LKR)', 'මුදල (රු.)'),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: (v) => (parseMinor(v ?? '') ?? 0) <= 0
                    ? s.enterPositiveAmount
                    : null,
                onSaved: (v) => amount = parseMinor(v!)!,
              ),
              TextFormField(
                initialValue: note,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: s.t('Note (optional)', 'සටහන (විකල්ප)'),
                ),
                onSaved: (v) => note = v?.trim() ?? '',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              form.currentState!.save();
              Navigator.pop(context, true);
            },
            child: Text(s.save),
          ),
        ],
      ),
    );
    if (saved != true || !context.mounted) return;
    await ref
        .read(ledgerProvider)
        .saveExpenseTemplate(
          id: existing?['id'] as int?,
          title: title,
          wallet: wallet,
          category: category,
          amount: amount,
          note: note,
        );
    if (context.mounted) ref.invalidate(_templatesProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppL10n.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('Expense templates', 'වියදම් අච්චු')),
        actions: [
          IconButton(
            tooltip: s.t('New expense template', 'නව වියදම් අච්චුව'),
            icon: const Icon(Icons.add),
            onPressed: wallets.isEmpty ? null : () => _edit(context, ref),
          ),
        ],
      ),
      body: ref
          .watch(_templatesProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(_templatesProvider),
                child: Text(s.retry),
              ),
            ),
            data: (rows) => rows.isEmpty
                ? Center(
                    child: Text(
                      s.t(
                        'Save frequent expenses as templates for quick entry.',
                        'ඉක්මන් ඇතුළත් කිරීම සඳහා නිතර සිදුවන වියදම් අච්චු ලෙස සුරකින්න.',
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      return Card(
                        child: ListTile(
                          title: Text(row['title'] as String),
                          subtitle: Text(
                            '${s.category(row['category'] as String)} · ${row['wallet_name']} · ${lkr(row['amount'] as int)}',
                          ),
                          onTap: () => _edit(context, ref, row),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: s.t('Use template', 'භාවිතා කරන්න'),
                                icon: const Icon(Icons.flash_on_outlined),
                                onPressed: () async {
                                  await ref
                                      .read(ledgerProvider)
                                      .saveEntry(
                                        kind: EntryKind.expense,
                                        wallet: row['wallet'] as int,
                                        amount: row['amount'] as int,
                                        category: row['category'] as String,
                                        note: row['note'] as String,
                                        date: DateTime.now(),
                                      );
                                  ref.invalidate(snapshotProvider);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(s.saved)),
                                    );
                                  }
                                },
                              ),
                              IconButton(
                                tooltip: s.delete,
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () async {
                                  await ref
                                      .read(ledgerProvider)
                                      .deleteExpenseTemplate(row['id'] as int);
                                  ref.invalidate(_templatesProvider);
                                },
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
}
