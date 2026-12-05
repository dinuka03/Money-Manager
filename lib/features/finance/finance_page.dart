import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_l10n.dart';
import '../ledger/ledger.dart';
import '../ledger/money.dart';
import '../reminders/reminder_bridge.dart';
import '../security/receipt_page.dart';

enum FinanceSection { debts, bills, split }

final _financeRows = FutureProvider.autoDispose
    .family<List<LedgerRow>, FinanceSection>((ref, section) {
      final ledger = ref.watch(ledgerProvider);
      return switch (section) {
        FinanceSection.debts => ledger.debtsWithBalances(),
        FinanceSection.bills => ledger.bills(),
        FinanceSection.split => Future.value([]),
      };
    });

class FinancePage extends ConsumerWidget {
  const FinancePage({super.key, required this.section, required this.wallets});

  final FinanceSection section;
  final List<LedgerRow> wallets;

  Future<void> _mutate(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function(Ledger) operation,
  ) async {
    try {
      await operation(ref.read(ledgerProvider));
      if (context.mounted) {
        ref.invalidate(_financeRows(section));
        ref.invalidate(snapshotProvider);
      }
      await refreshQuickNotification();
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Saved')));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not save. Check the amount or refresh the list.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _enter(
    BuildContext context,
    WidgetRef ref, {
    LedgerRow? debt,
  }) async {
    final ledger = ref.read(ledgerProvider);
    final custom = section == FinanceSection.debts
        ? <LedgerRow>[]
        : await ledger.customCategories();
    if (!context.mounted) return;
    final result = await showDialog<_Draft>(
      context: context,
      builder: (_) => _FinanceForm(
        section: section,
        wallets: wallets,
        debt: debt,
        categories: [
          ...expenseCategories,
          for (final row in custom)
            if (row['kind'] == 'expense') row['name'] as String,
        ],
      ),
    );
    if (result == null || !context.mounted) return;
    await _mutate(context, ref, (store) {
      final now = DateTime.now();
      if (debt != null) {
        return store.repayDebt(
          debt['id'] as int,
          result.wallet,
          result.amount,
          now,
          interest: result.interest,
        );
      }
      return switch (section) {
        FinanceSection.debts => store.createDebt(
          title: result.title,
          direction: result.direction,
          wallet: result.wallet,
          principal: result.amount,
          date: now,
          interest: result.interest,
        ),
        FinanceSection.bills => store.createBill(
          title: result.title,
          amount: result.amount,
          wallet: result.wallet,
          category: result.category,
          due: result.due,
          repeat: result.repeat,
          subscription: result.subscription,
        ),
        FinanceSection.split => store.saveSplitExpense(
          wallet: result.wallet,
          total: result.amount,
          parts: result.parts,
          date: now,
          note: result.title,
        ),
      };
    });
  }

  Future<void> _billAction(
    BuildContext context,
    WidgetRef ref,
    LedgerRow row, {
    required bool stop,
  }) async {
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          stop ? 'Stop this bill or subscription?' : 'Record this payment?',
        ),
        content: Text(
          '${row['title']} · ${lkr(row['amount'] as int)} · ${row['next_due']}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(stop ? 'Stop' : 'Record payment'),
          ),
        ],
      ),
    );
    if (agreed != true || !context.mounted) return;
    final id = row['id'] as int;
    await _mutate(
      context,
      ref,
      (store) => stop
          ? store.stopBill(id)
          : store.payBill(id, row['next_due'] as String, DateTime.now()),
    );
  }

  Future<void> _repayments(
    BuildContext context,
    WidgetRef ref,
    LedgerRow row,
  ) async {
    final history = await ref
        .read(ledgerProvider)
        .debtRepayments(row['id'] as int);
    if (!context.mounted) return;
    final selected = await showDialog<LedgerRow>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(row['title'] as String),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (history.isEmpty) const Text('No repayments recorded.'),
            for (final item in history)
              ListTile(
                title: Text(lkr(item['amount'] as int)),
                subtitle: Text(
                  '${item['component']} · ${_recordDay(item)}${item['reversed_at'] == null ? '' : ' · Reversed'}',
                ),
                trailing: item['reversed_at'] != null
                    ? null
                    : TextButton(
                        onPressed: () => Navigator.pop(context, item),
                        child: const Text('Reverse'),
                      ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    if (selected == null || !context.mounted) return;
    if (!await _confirmReversal(context) || !context.mounted) return;
    await _mutate(
      context,
      ref,
      (store) => store.reverseFinancialRecord(
        selected['component'] as String,
        selected['id'] as int,
      ),
    );
  }

  Future<void> _billPayments(
    BuildContext context,
    WidgetRef ref,
    LedgerRow row,
  ) async {
    final s = AppL10n.of(context);
    final history = await ref
        .read(ledgerProvider)
        .billPaymentHistory(row['id'] as int);
    if (!context.mounted) return;
    final selected = await showDialog<LedgerRow>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${row['title']} · ${s.paymentHistory}'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (history.isEmpty) Text(s.noPaymentsRecorded),
            for (final item in history)
              ListTile(
                title: Text(lkr(item['amount'] as int)),
                subtitle: Text(
                  '${item['due']} · ${_recordDay(item)}${item['reversed_at'] == null ? '' : ' · ${s.reversed}'}',
                ),
                trailing: item['reversed_at'] != null
                    ? null
                    : TextButton(
                        onPressed: () => Navigator.pop(context, item),
                        child: Text(s.reverse),
                      ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(s.close),
          ),
        ],
      ),
    );
    if (selected == null || !context.mounted) return;
    if (!await _confirmReversal(context) || !context.mounted) return;
    await _mutate(
      context,
      ref,
      (store) => store.reverseBillPayment(selected['entry'] as int),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppL10n.of(context);
    final today = financialDay(DateTime.now());
    final title = switch (section) {
      FinanceSection.debts => s.debts,
      FinanceSection.bills => s.bills,
      FinanceSection.split => s.splitExpense,
    };
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ref
          .watch(_financeRows(section))
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(_financeRows(section)),
                child: const Text('Could not load. Retry'),
              ),
            ),
            data: (rows) => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (section == FinanceSection.split)
                  const Text(
                    'Distribute one expense across categories. The lines must add up to the total.',
                  ),
                if (wallets.isEmpty)
                  const Text('Add a wallet before recording a transaction.'),
                FilledButton(
                  onPressed: wallets.isEmpty
                      ? null
                      : () => _enter(context, ref),
                  child: Text(switch (section) {
                    FinanceSection.debts => 'Record debt',
                    FinanceSection.bills => 'Add bill or subscription',
                    FinanceSection.split => 'New split expense',
                  }),
                ),
                if (section == FinanceSection.debts)
                  for (final row in rows)
                    Card(
                      child: ListTile(
                        title: Text(row['title'] as String),
                        subtitle: Text(
                          '${row['direction']} · ${lkr(row['outstanding'] as int)} outstanding\n${lkr(row['principal_due'] as int)} principal · ${lkr(row['interest_due'] as int)} interest',
                        ),
                        onTap: () => _repayments(context, ref, row),
                        trailing: TextButton(
                          onPressed: row['outstanding'] == 0
                              ? null
                              : () => _enter(context, ref, debt: row),
                          child: const Text('Repay'),
                        ),
                      ),
                    ),
                if (section == FinanceSection.bills)
                  for (final row in rows)
                    Card(
                      child: ListTile(
                        title: Text(row['title'] as String),
                        subtitle: Text(
                          '${row['subscription'] == 1 ? 'Subscription' : 'Bill'} · ${s.periodLabel(row['frequency'] as String)}\n${lkr(row['amount'] as int)} · ${row['active'] == 1 ? 'Due ${row['next_due']}' : 'Closed'}',
                        ),
                        isThreeLine: true,
                        onTap: () => _billPayments(context, ref, row),
                        trailing: row['active'] != 1
                            ? null
                            : PopupMenuButton<bool>(
                                onSelected: (stop) =>
                                    _billAction(context, ref, row, stop: stop),
                                itemBuilder: (_) => [
                                  PopupMenuItem(
                                    value: false,
                                    enabled:
                                        (row['next_due'] as String).compareTo(
                                          today,
                                        ) <=
                                        0,
                                    child: const Text('Record payment'),
                                  ),
                                  const PopupMenuItem(
                                    value: true,
                                    child: Text('Stop'),
                                  ),
                                ],
                              ),
                      ),
                    ),
              ],
            ),
          ),
    );
  }
}

typedef _Draft = ({
  String title,
  int wallet,
  int amount,
  int interest,
  DebtDirection direction,
  String category,
  DateTime due,
  RepeatInterval? repeat,
  bool subscription,
  List<ExpensePart> parts,
});

class _FinanceForm extends StatefulWidget {
  const _FinanceForm({
    required this.section,
    required this.wallets,
    required this.categories,
    this.debt,
  });
  final FinanceSection section;
  final List<LedgerRow> wallets;
  final List<String> categories;
  final LedgerRow? debt;

  @override
  State<_FinanceForm> createState() => _FinanceFormState();
}

class _SplitLine {
  String? category;
  int amount = 0;
}

class _FinanceFormState extends State<_FinanceForm> {
  final form = GlobalKey<FormState>();
  late int wallet = widget.wallets.first['id'] as int;
  String title = '';
  int amount = 0;
  int interest = 0;
  DebtDirection direction = DebtDirection.borrowed;
  String? category;
  DateTime due = DateTime.now();
  RepeatInterval? repeat;
  bool subscription = false;
  final lines = [_SplitLine(), _SplitLine()];
  String? error;

  @override
  Widget build(BuildContext context) {
    final isDebt = widget.section == FinanceSection.debts;
    final isSplit = widget.section == FinanceSection.split;
    final isBill = widget.section == FinanceSection.bills;
    return AlertDialog(
      title: Text(
        widget.debt != null
            ? 'Record repayment'
            : isDebt
            ? 'Record debt'
            : isBill
            ? 'Add bill or subscription'
            : 'Split expense',
      ),
      scrollable: true,
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.debt == null)
              TextFormField(
                maxLength: 80,
                decoration: InputDecoration(
                  labelText: isSplit ? 'Note (optional)' : 'Name',
                ),
                validator: (value) => !isSplit && (value ?? '').trim().isEmpty
                    ? 'Enter a name'
                    : null,
                onSaved: (value) => title = value ?? '',
              ),
            DropdownButtonFormField<int>(
              initialValue: wallet,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Wallet'),
              items: [
                for (final row in widget.wallets)
                  DropdownMenuItem(
                    value: row['id'] as int,
                    child: Text(
                      row['name'] as String,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => wallet = value!,
            ),
            if (isDebt && widget.debt == null)
              DropdownButtonFormField<DebtDirection>(
                initialValue: direction,
                decoration: const InputDecoration(labelText: 'Direction'),
                items: const [
                  DropdownMenuItem(
                    value: DebtDirection.borrowed,
                    child: Text('Borrowed money'),
                  ),
                  DropdownMenuItem(
                    value: DebtDirection.lent,
                    child: Text('Lent money'),
                  ),
                ],
                onChanged: (value) => direction = value!,
              ),
            _amountField(
              isDebt ? 'Principal (Rs.)' : 'Total amount (Rs.)',
              (value) => amount = value,
              optional: widget.debt != null,
            ),
            if (isDebt)
              _amountField(
                widget.debt == null
                    ? 'Agreed total interest (Rs., optional)'
                    : 'Interest paid (Rs., optional)',
                (value) => interest = value,
                optional: true,
              ),
            if (isBill) ...[
              _categoryField((value) => category = value),
              OutlinedButton(
                onPressed: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: due,
                    firstDate: DateTime(1900),
                    lastDate: DateTime(2100),
                  );
                  if (date != null && mounted) setState(() => due = date);
                },
                child: Text('Due ${financialDay(due)}'),
              ),
              DropdownButtonFormField<RepeatInterval>(
                initialValue: repeat,
                decoration: const InputDecoration(labelText: 'Repeat'),
                items: [
                  const DropdownMenuItem(child: Text('Once')),
                  for (final item in RepeatInterval.values)
                    DropdownMenuItem(value: item, child: Text(item.name)),
                ],
                onChanged: (value) => repeat = value,
              ),
              SwitchListTile(
                title: const Text('Subscription'),
                value: subscription,
                onChanged: (value) => setState(() => subscription = value),
              ),
            ],
            if (isSplit) ...[
              for (final (index, line) in lines.indexed)
                Column(
                  key: ObjectKey(line),
                  children: [
                    _categoryField((value) => line.category = value),
                    _amountField(
                      'Line ${index + 1} amount (Rs.)',
                      (value) => line.amount = value,
                    ),
                    if (index >= 2)
                      TextButton(
                        onPressed: () => setState(() => lines.remove(line)),
                        child: Text('Remove line ${index + 1}'),
                      ),
                  ],
                ),
              TextButton(
                onPressed: lines.length < 20
                    ? () => setState(() => lines.add(_SplitLine()))
                    : null,
                child: const Text('Add category line'),
              ),
            ],
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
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
            if (isDebt && amount + interest == 0) {
              setState(() => error = 'Enter a principal or interest amount.');
              return;
            }
            if (isSplit &&
                lines.fold(0, (sum, line) => sum + line.amount) != amount) {
              setState(() => error = 'The lines must add up to the total.');
              return;
            }
            if (subscription && repeat == null) {
              setState(
                () => error = 'Choose a repeat interval for subscriptions.',
              );
              return;
            }
            Navigator.pop(context, (
              title: title,
              wallet: wallet,
              amount: amount,
              interest: interest,
              direction: direction,
              category: category ?? '',
              due: due,
              repeat: repeat,
              subscription: subscription,
              parts: isSplit
                  ? [
                      for (final line in lines)
                        (category: line.category!, amount: line.amount),
                    ]
                  : <ExpensePart>[],
            ));
          },
          child: const Text('Save'),
        ),
      ],
    );
  }

  Widget _categoryField(ValueChanged<String> save) =>
      DropdownButtonFormField<String>(
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Category'),
        items: [
          for (final name in widget.categories)
            DropdownMenuItem(
              value: name,
              child: Text(name, overflow: TextOverflow.ellipsis),
            ),
        ],
        validator: (value) => value == null ? 'Choose a category' : null,
        onChanged: (_) {},
        onSaved: (value) => save(value!),
      );
}

Widget _amountField(
  String label,
  ValueChanged<int> save, {
  bool optional = false,
}) => TextFormField(
  decoration: InputDecoration(labelText: label),
  keyboardType: const TextInputType.numberWithOptions(decimal: true),
  validator: (value) {
    final text = value?.trim() ?? '';
    if (optional && text.isEmpty) return null;
    final amount = parseMinor(text);
    return amount == null || (!optional && amount == 0)
        ? 'Enter a valid amount'
        : null;
  },
  onSaved: (value) => save(parseMinor(value ?? '') ?? 0),
);

String _recordDay(LedgerRow row) =>
    financialDay(DateTime.fromMillisecondsSinceEpoch(row['occurred'] as int));

Future<bool> _confirmReversal(BuildContext context) async {
  final s = AppL10n.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(s.confirmReversalTitle),
          content: Text(s.confirmReversalBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(s.reverse),
            ),
          ],
        ),
      ) ??
      false;
}

final _refunds = FutureProvider.autoDispose.family<List<LedgerRow>, int>(
  (ref, id) => ref.watch(ledgerProvider).refundHistory(id),
);

final _entryMeta = FutureProvider.autoDispose
    .family<
      ({
        int? reversedAt,
        bool isBillPayment,
        int? splitGroupId,
        bool isSplitExpense,
      }),
      int
    >((ref, id) => ref.watch(ledgerProvider).entryReversalInfo(id));

class RefundPage extends ConsumerWidget {
  const RefundPage({super.key, required this.expense});

  final LedgerRow expense;

  Future<void> _change(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function(Ledger) save,
  ) async {
    try {
      await save(ref.read(ledgerProvider));
      if (context.mounted) {
        final id = expense['id'] as int;
        ref.invalidate(_refunds(id));
        ref.invalidate(_shares(id));
        ref.invalidate(_entryMeta(id));
        ref.invalidate(snapshotProvider);
      }
      await refreshQuickNotification();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save. Check the available amount.'),
          ),
        );
      }
    }
  }

  Future<void> _editShare(
    BuildContext context,
    WidgetRef ref, {
    LedgerRow? share,
  }) async {
    final wallets = (await ref.read(snapshotProvider.future)).wallets;
    if (!context.mounted || wallets.isEmpty) return;
    final form = GlobalKey<FormState>();
    var person = '';
    var amount = 0;
    var wallet = expense['wallet'] as int;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(share == null ? 'Add person’s share' : 'Record settlement'),
        scrollable: true,
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (share == null)
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Person'),
                  maxLength: 80,
                  validator: (value) =>
                      (value ?? '').trim().isEmpty ? 'Enter a name' : null,
                  onSaved: (value) => person = value!,
                )
              else
                DropdownButtonFormField<int>(
                  initialValue: wallet,
                  decoration: const InputDecoration(
                    labelText: 'Receiving wallet',
                  ),
                  isExpanded: true,
                  items: [
                    for (final row in wallets)
                      DropdownMenuItem(
                        value: row['id'] as int,
                        child: Text(row['name'] as String),
                      ),
                  ],
                  onChanged: (value) => wallet = value!,
                ),
              _amountField('Amount (Rs.)', (value) => amount = value),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              form.currentState!.save();
              Navigator.pop(context, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await _change(
      context,
      ref,
      (ledger) => share == null
          ? ledger.addExpenseShare(expense['id'] as int, person, amount)
          : ledger.settleExpenseShare(
              share['id'] as int,
              wallet,
              amount,
              DateTime.now(),
            ),
    );
  }

  Future<void> _settlements(
    BuildContext context,
    WidgetRef ref,
    LedgerRow share,
  ) async {
    final history = await ref
        .read(ledgerProvider)
        .shareReceipts(share['id'] as int);
    if (!context.mounted) return;
    final selected = await showDialog<LedgerRow>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(share['person'] as String),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (history.isEmpty) const Text('No settlements recorded.'),
            for (final row in history)
              ListTile(
                title: Text(lkr(row['amount'] as int)),
                subtitle: Text(
                  '${_recordDay(row)}${row['reversed_at'] == null ? '' : ' · Reversed'}',
                ),
                trailing: row['reversed_at'] != null
                    ? null
                    : TextButton(
                        onPressed: () => Navigator.pop(context, row),
                        child: const Text('Reverse'),
                      ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    if (selected == null || !context.mounted) return;
    if (!await _confirmReversal(context) || !context.mounted) return;
    await _change(
      context,
      ref,
      (ledger) =>
          ledger.reverseFinancialRecord('settlement', selected['id'] as int),
    );
  }

  Future<void> _refund(
    BuildContext context,
    WidgetRef ref,
    int id,
    int remaining,
  ) async {
    final form = GlobalKey<FormState>();
    var amount = 0;
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Record refund'),
        content: Form(
          key: form,
          child: _amountField(
            'Refund amount (up to ${lkr(remaining)})',
            (value) => amount = value,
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
              Navigator.pop(context, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (agreed != true || !context.mounted) return;
    try {
      await ref.read(ledgerProvider).recordRefund(id, amount, DateTime.now());
      if (context.mounted) {
        ref.invalidate(_refunds(id));
        ref.invalidate(snapshotProvider);
      }
      await refreshQuickNotification();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not record refund. Check the refundable amount.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppL10n.of(context);
    final id = expense['id'] as int;
    final shares = ref.watch(_shares(id));
    final meta = ref.watch(_entryMeta(id)).valueOrNull;
    final isReversed = meta?.reversedAt != null;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('Expense details', 'වියදම් විස්තර'))),
      body: ref
          .watch(_refunds(id))
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(_refunds(id)),
                child: Text(
                  s.t(
                    'Could not load. Retry',
                    'පූරණය කළ නොහැක. නැවත උත්සාහ කරන්න',
                  ),
                ),
              ),
            ),
            data: (items) {
              final refunded = items
                  .where((row) => row['reversed_at'] == null)
                  .fold<int>(0, (sum, row) => sum + (row['amount'] as int));
              final allocated = (shares.valueOrNull ?? []).fold<int>(
                0,
                (sum, row) => sum + (row['amount'] as int),
              );
              final remaining =
                  (expense['amount'] as int) - refunded - allocated;
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  ListTile(
                    title: Text(s.category(expense['category'] as String)),
                    subtitle: Text(
                      '${lkr(expense['amount'] as int)} original · ${lkr(remaining)} refundable${isReversed ? ' · ${s.reversed}' : ''}',
                    ),
                  ),
                  if (!isReversed && meta?.isBillPayment == true)
                    OutlinedButton(
                      onPressed: () async {
                        if (!await _confirmReversal(context) ||
                            !context.mounted) {
                          return;
                        }
                        await _change(
                          context,
                          ref,
                          (ledger) => ledger.reverseBillPayment(id),
                        );
                      },
                      child: Text(s.reversePayment),
                    ),
                  if (!isReversed && meta?.isSplitExpense == true) ...[
                    OutlinedButton(
                      onPressed: () async {
                        if (!await _confirmReversal(context) ||
                            !context.mounted) {
                          return;
                        }
                        await _change(
                          context,
                          ref,
                          (ledger) => ledger.reverseSplitEntry(id),
                        );
                      },
                      child: Text(s.reverseSplitLine),
                    ),
                    if (meta?.splitGroupId != null)
                      OutlinedButton(
                        onPressed: () async {
                          if (!await _confirmReversal(context) ||
                              !context.mounted) {
                            return;
                          }
                          await _change(
                            context,
                            ref,
                            (ledger) =>
                                ledger.reverseSplitGroup(meta!.splitGroupId!),
                          );
                        },
                        child: Text(s.reverseEntireSplit),
                      ),
                  ],
                  FilledButton(
                    onPressed: isReversed || remaining <= 0 || !shares.hasValue
                        ? null
                        : () => _refund(context, ref, id, remaining),
                    child: Text(s.t('Record refund', 'ආපසු ගෙවීම සටහන් කරන්න')),
                  ),
                  if (Platform.isAndroid)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.receipt_long_outlined),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ReceiptPage(entry: id),
                        ),
                      ),
                      label: const Text('Receipt photo'),
                    ),
                  for (final row in items)
                    ListTile(
                      title: Text(lkr(row['amount'] as int)),
                      subtitle: Text(
                        '${_recordDay(row)}${row['reversed_at'] == null ? '' : ' · Reversed'}',
                      ),
                      trailing: row['reversed_at'] != null
                          ? null
                          : TextButton(
                              onPressed: () async {
                                if (!await _confirmReversal(context) ||
                                    !context.mounted) {
                                  return;
                                }
                                await _change(
                                  context,
                                  ref,
                                  (ledger) => ledger.reverseFinancialRecord(
                                    'refund',
                                    row['id'] as int,
                                  ),
                                );
                              },
                              child: const Text('Reverse'),
                            ),
                    ),
                  const Divider(),
                  Text(
                    'Shared expense',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  OutlinedButton(
                    onPressed: remaining <= 0 || !shares.hasValue
                        ? null
                        : () => _editShare(context, ref),
                    child: const Text('Add person’s share'),
                  ),
                  for (final row in shares.valueOrNull ?? <LedgerRow>[])
                    ListTile(
                      title: Text(row['person'] as String),
                      subtitle: Text(
                        '${lkr(row['received'] as int)} of ${lkr(row['amount'] as int)} settled',
                      ),
                      onTap: () => _settlements(context, ref, row),
                      trailing: TextButton(
                        onPressed: row['received'] == row['amount']
                            ? null
                            : () => _editShare(context, ref, share: row),
                        child: const Text('Settle'),
                      ),
                    ),
                ],
              );
            },
          ),
    );
  }
}

final _shares = FutureProvider.autoDispose.family<List<LedgerRow>, int>(
  (ref, id) => ref.watch(ledgerProvider).expenseShares(id),
);
