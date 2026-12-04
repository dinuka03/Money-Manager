import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/ledger.dart';
import '../ledger/money.dart';

enum OrganizationSection { categories, recurring, shopping, wishlist }

final _items = FutureProvider.autoDispose
    .family<List<LedgerRow>, OrganizationSection>((ref, section) {
      final ledger = ref.watch(ledgerProvider);
      return switch (section) {
        OrganizationSection.categories => ledger.customCategories(
          includeArchived: true,
        ),
        OrganizationSection.recurring => ledger.recurringRules(),
        _ => ledger.listItems(section.name),
      };
    });

class OrganizationPage extends ConsumerWidget {
  const OrganizationPage({
    super.key,
    required this.section,
    required this.title,
  });

  final OrganizationSection section;
  final String title;

  Future<void> mutate(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function(Ledger) operation,
  ) async {
    try {
      await operation(ref.read(ledgerProvider));
      if (context.mounted) ref.invalidate(_items(section));
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save. Check your input and try again.'),
          ),
        );
      }
    }
  }

  Future<void> add(
    BuildContext context,
    WidgetRef ref,
    List<LedgerRow> rows,
  ) async {
    final draft =
        await showDialog<({String name, EntryKind kind, String? parent})>(
          context: context,
          builder: (_) => _ItemForm(
            categories: section == OrganizationSection.categories,
            rows: rows,
          ),
        );
    if (draft == null || !context.mounted) return;
    await mutate(
      context,
      ref,
      (ledger) => section == OrganizationSection.categories
          ? ledger.createCategory(draft.kind, draft.name, parent: draft.parent)
          : ledger.addListItem(section.name, draft.name),
    );
  }

  Future<void> remove(BuildContext context, WidgetRef ref, int id) async {
    final recurring = section == OrganizationSection.recurring;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          recurring ? 'Stop this recurring transaction?' : 'Remove this item?',
        ),
        content: recurring
            ? const Text('Previously posted transactions remain in history.')
            : null,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(recurring ? 'Stop' : 'Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await mutate(
      context,
      ref,
      (ledger) =>
          recurring ? ledger.stopRecurring(id) : ledger.removeListItem(id),
    );
  }

  Future<void> _editCategory(
    BuildContext context,
    WidgetRef ref,
    LedgerRow row,
    String action,
  ) async {
    final kind = EntryKind.values.byName(row['kind'] as String);
    final name = row['name'] as String;
    if (action != 'rename') {
      await mutate(
        context,
        ref,
        (ledger) => ledger.archiveCategory(kind, name, action == 'archive'),
      );
      return;
    }
    final form = GlobalKey<FormState>();
    var label = '';
    final next = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename category'),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: name.split(' / ').last,
            decoration: const InputDecoration(labelText: 'Category name'),
            maxLength: 60,
            validator: (value) =>
                (value ?? '').trim().isEmpty || (value ?? '').contains('/')
                ? 'Enter a name without slashes'
                : null,
            onSaved: (value) => label = value!.trim(),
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
              Navigator.pop(context, label);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (next == null || !context.mounted) return;
    await mutate(
      context,
      ref,
      (ledger) => ledger.renameCategory(kind, name, next),
    );
    if (context.mounted) ref.invalidate(snapshotProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: ref
        .watch(_items(section))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(_items(section)),
              child: const Text('Could not load. Retry'),
            ),
          ),
          data: (rows) => ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: rows.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return section == OrganizationSection.recurring
                    ? const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Text(
                          'Set Repeat when adding an income or expense. Due entries are posted when you open the app.',
                        ),
                      )
                    : FilledButton.icon(
                        onPressed: () => add(context, ref, rows),
                        icon: const Icon(Icons.add),
                        label: Text(
                          section == OrganizationSection.categories
                              ? 'New category'
                              : 'Add item',
                        ),
                      );
              }
              final row = rows[index - 1];
              switch (section) {
                case OrganizationSection.categories:
                  return Card(
                    child: ListTile(
                      title: Text(row['name'] as String),
                      subtitle: Text(
                        '${row['kind']}${row['archived'] == 1 ? ' · Archived' : ''}',
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (action) =>
                            _editCategory(context, ref, row, action),
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: 'rename',
                            child: Text('Rename'),
                          ),
                          if (row['archived'] == 1)
                            const PopupMenuItem(
                              value: 'unarchive',
                              child: Text('Unarchive'),
                            )
                          else
                            const PopupMenuItem(
                              value: 'archive',
                              child: Text('Archive'),
                            ),
                        ],
                      ),
                    ),
                  );
                case OrganizationSection.recurring:
                  return Card(
                    child: ListTile(
                      title: Text(row['category'] as String),
                      subtitle: Text(
                        '${lkr(row['amount'] as int)} · ${row['frequency']}',
                      ),
                      trailing: IconButton(
                        tooltip: 'Stop repeating',
                        icon: const Icon(Icons.stop_circle_outlined),
                        onPressed: () => remove(context, ref, row['id'] as int),
                      ),
                    ),
                  );
                default:
                  return Card(
                    child: ListTile(
                      title: Text(row['title'] as String),
                      leading: Checkbox(
                        semanticLabel: row['title'] as String,
                        value: row['done'] == 1,
                        onChanged: (checked) => mutate(
                          context,
                          ref,
                          (ledger) => ledger.markListItem(
                            row['id'] as int,
                            checked == true,
                          ),
                        ),
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove item',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => remove(context, ref, row['id'] as int),
                      ),
                    ),
                  );
              }
            },
          ),
        ),
  );
}

class _ItemForm extends StatefulWidget {
  const _ItemForm({required this.categories, required this.rows});

  final bool categories;
  final List<LedgerRow> rows;

  @override
  State<_ItemForm> createState() => _ItemFormState();
}

class _ItemFormState extends State<_ItemForm> {
  final form = GlobalKey<FormState>();
  EntryKind kind = EntryKind.expense;
  String? parent;
  String name = '';

  @override
  Widget build(BuildContext context) {
    final builtIn = kind == EntryKind.expense
        ? expenseCategories
        : incomeCategories;
    final roots = [
      ...builtIn.where((item) => !item.contains('/')),
      for (final row in widget.rows)
        if (row['kind'] == kind.name &&
            row['archived'] != 1 &&
            !(row['name'] as String).contains('/'))
          row['name'] as String,
    ];
    return AlertDialog(
      title: Text(widget.categories ? 'New category' : 'Add item'),
      scrollable: true,
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.categories) ...[
              DropdownButtonFormField<EntryKind>(
                initialValue: kind,
                decoration: const InputDecoration(labelText: 'Type'),
                items: const [
                  DropdownMenuItem(
                    value: EntryKind.expense,
                    child: Text('Expense'),
                  ),
                  DropdownMenuItem(
                    value: EntryKind.income,
                    child: Text('Income'),
                  ),
                ],
                onChanged: (value) => setState(() {
                  kind = value!;
                  parent = null;
                }),
              ),
              DropdownButtonFormField<String>(
                key: ValueKey(kind),
                initialValue: parent,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Parent category'),
                items: [
                  const DropdownMenuItem(child: Text('None')),
                  for (final root in roots)
                    DropdownMenuItem(
                      value: root,
                      child: Text(root, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) => parent = value,
              ),
            ],
            TextFormField(
              maxLength: widget.categories ? 60 : 100,
              decoration: const InputDecoration(labelText: 'Name'),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Enter a name' : null,
              onSaved: (value) => name = value!.trim(),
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
            Navigator.pop(context, (name: name, kind: kind, parent: parent));
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
