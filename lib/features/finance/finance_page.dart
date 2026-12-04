import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
        );
      }
      return switch (section) {
        FinanceSection.debts => store.createDebt(
          title: result.title,
          direction: result.direction,
          wallet: result.wallet,
          principal: result.amount,
          date: now,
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
    await showDialog<void>(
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
                  financialDay(
                    DateTime.fromMillisecondsSinceEpoch(
                      item['occurred'] as int,
                    ),
                  ),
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
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = financialDay(DateTime.now());
    final title = switch (section) {
      FinanceSection.debts => 'Debts',
      FinanceSection.bills => 'Bills and subscriptions',
      FinanceSection.split => 'Split expense',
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
                          '${row['direction']} · ${lkr(row['outstanding'] as int)} outstanding',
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
                          '${row['subscription'] == 1 ? 'Subscription' : 'Bill'} · ${row['frequency']}\n${lkr(row['amount'] as int)} · ${row['active'] == 1 ? 'Due ${row['next_due']}' : 'Closed'}',
                        ),
                        isThreeLine: true,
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
            _amountField('Total amount (Rs.)', (value) => amount = value),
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

Widget _amountField(String label, ValueChanged<int> save) => TextFormField(
  decoration: InputDecoration(labelText: label),
  keyboardType: const TextInputType.numberWithOptions(decimal: true),
  validator: (value) =>
      (parseMinor(value ?? '') ?? 0) <= 0 ? 'Enter a positive amount' : null,
  onSaved: (value) => save(parseMinor(value!)!),
);

final _refunds = FutureProvider.autoDispose.family<List<LedgerRow>, int>(
  (ref, id) => ref.watch(ledgerProvider).refundHistory(id),
);

class RefundPage extends ConsumerWidget {
  const RefundPage({super.key, required this.expense});

  final LedgerRow expense;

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
    final id = expense['id'] as int;
    return Scaffold(
      appBar: AppBar(title: const Text('Expense refunds')),
      body: ref
          .watch(_refunds(id))
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(_refunds(id)),
                child: const Text('Could not load. Retry'),
              ),
            ),
            data: (items) {
              final refunded = items.fold<int>(
                0,
                (sum, row) => sum + (row['amount'] as int),
              );
              final remaining = (expense['amount'] as int) - refunded;
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  ListTile(
                    title: Text(expense['category'] as String),
                    subtitle: Text(
                      '${lkr(expense['amount'] as int)} original · ${lkr(remaining)} refundable',
                    ),
                  ),
                  FilledButton(
                    onPressed: remaining <= 0
                        ? null
                        : () => _refund(context, ref, id, remaining),
                    child: const Text('Record refund'),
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
                        financialDay(
                          DateTime.fromMillisecondsSinceEpoch(
                            row['occurred'] as int,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
    );
  }
}
