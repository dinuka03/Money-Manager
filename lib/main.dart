import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'features/budgets/budgets_page.dart';
import 'features/budgets/budget.dart';
import 'features/ledger/history_page.dart';
import 'features/ledger/ledger.dart';
import 'features/ledger/money.dart';
import 'features/reminders/reminder_bridge.dart';
import 'features/reminders/meal_report.dart';
import 'features/reminders/reminders_page.dart';
import 'features/savings/savings_page.dart';
import 'features/organization/organization_page.dart';
import 'features/organization/planner_page.dart';
import 'features/organization/spending_report.dart';
import 'features/organization/templates_page.dart';
import 'features/updates/update_page.dart';
import 'features/dashboard/dashboard_panels.dart';
import 'features/dashboard/section_tiles.dart';
import 'features/finance/finance_page.dart';
import 'features/l10n/app_l10n.dart';
import 'features/security/backup_page.dart';
import 'features/security/security_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(ProviderScope(child: MoneyTrack(prefs: prefs)));
}

class MoneyTrack extends StatefulWidget {
  const MoneyTrack({super.key, required this.prefs});
  final SharedPreferences prefs;
  @override
  State<MoneyTrack> createState() => _MoneyTrackState();
}

class _MoneyTrackState extends State<MoneyTrack> with WidgetsBindingObserver {
  final protection = GlobalKey<ProtectionGateState>();
  late int mode = widget.prefs.getInt('mode') ?? 0;
  late int accent = widget.prefs.getInt('accent') ?? 0;
  late int lang = widget.prefs.getInt('lang') ?? 0;
  late bool reduced = widget.prefs.getBool('reduced') ?? false;
  late bool hidden = widget.prefs.getBool('hidden') ?? false;

  bool get isSinhala => switch (lang) {
    1 => false,
    2 => true,
    _ => WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'si',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isAndroid) {
      reminderChannel.invokeMethod<void>('setLang', lang).catchError((_) {});
    }
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (lang == 0) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  ThemeData theme(bool dark) {
    final surface = dark ? Colors.black : Colors.white;
    final primary = [
      Color(dark ? 0xff10b981 : 0xff059669),
      const Color(0xff2563eb),
      const Color(0xffeab308),
    ][accent];
    final text = dark ? Colors.white : const Color(0xff111827);
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: surface,
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Color(dark ? 0xff101c17 : 0xffddf8eb),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 23,
            color: states.contains(WidgetState.selected)
                ? Color(dark ? 0xff10b981 : 0xff047857)
                : Color(dark ? 0xffb0b0b0 : 0xff4b5563),
          ),
        ),
      ),
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: primary,
            brightness: dark ? Brightness.dark : Brightness.light,
          ).copyWith(
            surface: surface,
            surfaceTint: Colors.transparent,
            onSurface: text,
            secondaryContainer: Color(dark ? 0xff101c17 : 0xffddf8eb),
            onSecondaryContainer: text,
            onSurfaceVariant: Color(dark ? 0xffb0b0b0 : 0xff6b7280),
            outlineVariant: Color(dark ? 0xff262626 : 0xffe5e7eb),
            error: Color(dark ? 0xffe5484d : 0xffdc2626),
          ),
      cardTheme: CardThemeData(
        color: Color(dark ? 0xff121212 : 0xfff3f4f6),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
  }

  void settings(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => StatefulBuilder(
        builder: (context, refresh) {
          final s = AppL10n.of(context);
          return SafeArea(
            child: ListView(
              key: const ValueKey('settings-sheet'),
              shrinkWrap: true,
              padding: const EdgeInsets.all(20),
              children: [
                Text(s.settings, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                Text(
                  s.t('Appearance and language', 'පෙනුම සහ භාෂාව'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                DropdownButtonFormField<int>(
                  initialValue: lang,
                  decoration: InputDecoration(labelText: s.language),
                  items: options([s.system, s.english, s.sinhala]),
                  onChanged: (value) {
                    setState(() => lang = value!);
                    widget.prefs.setInt('lang', lang);
                    if (Platform.isAndroid) {
                      reminderChannel.invokeMethod<void>('setLang', lang);
                    }
                    refresh(() {});
                  },
                ),
                DropdownButtonFormField<int>(
                  initialValue: mode,
                  decoration: InputDecoration(labelText: s.theme),
                  items: options([s.system, s.light, s.dark]),
                  onChanged: (value) {
                    setState(() => mode = value!);
                    widget.prefs.setInt('mode', mode);
                    refresh(() {});
                  },
                ),
                DropdownButtonFormField<int>(
                  initialValue: accent,
                  decoration: InputDecoration(labelText: s.accent),
                  items: options([s.green, s.blue, s.gold]),
                  onChanged: (value) {
                    setState(() => accent = value!);
                    widget.prefs.setInt('accent', accent);
                    refresh(() {});
                  },
                ),
                SwitchListTile(
                  title: Text(s.reduceMotion),
                  value: reduced,
                  onChanged: (value) {
                    setState(() => reduced = value);
                    widget.prefs.setBool('reduced', reduced);
                    refresh(() {});
                  },
                ),
                const Divider(),
                Text(
                  s.t(
                    'Privacy and app settings',
                    'පෞද්ගලිකත්වය සහ යෙදුම් සැකසුම්',
                  ),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                ListTile(
                  leading: const TintedIcon(
                    Icons.notifications_outlined,
                    Color(0xffeab308),
                  ),
                  title: Text(s.reminders),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const RemindersPage(),
                    ),
                  ),
                ),
                if (Platform.isAndroid) ...[
                  ListTile(
                    leading: const TintedIcon(
                      Icons.lock_outline,
                      Color(0xff8b5cf6),
                    ),
                    title: Text(s.security),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SecurityPage(
                          refreshGate: () async {
                            await protection.currentState?.refresh();
                          },
                        ),
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const TintedIcon(
                      Icons.backup_outlined,
                      Color(0xff2563eb),
                    ),
                    title: Text(s.encryptedBackup),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => BackupPage(
                          prefs: widget.prefs,
                          onRestored: () {
                            setState(() {
                              mode = widget.prefs.getInt('mode') ?? 0;
                              accent = widget.prefs.getInt('accent') ?? 0;
                              lang = widget.prefs.getInt('lang') ?? 0;
                              reduced =
                                  widget.prefs.getBool('reduced') ?? false;
                              hidden = widget.prefs.getBool('hidden') ?? false;
                            });
                            if (Platform.isAndroid) {
                              reminderChannel
                                  .invokeMethod<void>('setLang', lang)
                                  .catchError((_) {});
                            }
                          },
                        ),
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const TintedIcon(
                      Icons.system_update_outlined,
                      Color(0xff059669),
                    ),
                    title: Text(s.checkForUpdates),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const UpdatePage(),
                      ),
                    ),
                  ),
                ],
                ListTile(
                  title: const Text('MoneyTrack 1.0.0'),
                  subtitle: Text(s.tagline),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AppL10n(
    si: isSinhala,
    child: MaterialApp(
      title: 'MoneyTrack',
      locale: Locale(isSinhala ? 'si' : 'en'),
      supportedLocales: const [Locale('en'), Locale('si')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      theme: theme(false),
      darkTheme: theme(true),
      themeMode: ThemeMode.values[mode],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduced || MediaQuery.disableAnimationsOf(context),
        ),
        child: Platform.isAndroid
            ? ProtectionGate(key: protection, child: child!)
            : child!,
      ),
      home: Dashboard(
        hidden: hidden,
        settings: settings,
        toggle: () {
          setState(() => hidden = !hidden);
          widget.prefs.setBool('hidden', hidden);
        },
      ),
    ),
  );
}

List<DropdownMenuItem<int>> options(List<String> labels) => [
  for (final (id, title) in labels.indexed)
    DropdownMenuItem(value: id, child: Text(title)),
];

class Dashboard extends ConsumerStatefulWidget {
  const Dashboard({
    super.key,
    required this.hidden,
    required this.settings,
    required this.toggle,
  });
  final bool hidden;
  final ValueChanged<BuildContext> settings;
  final VoidCallback toggle;
  @override
  ConsumerState<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends ConsumerState<Dashboard>
    with WidgetsBindingObserver {
  int tab = 0;
  bool reportsOpened = false;
  bool entryOpen = false;

  @override
  void initState() {
    super.initState();
    if (!Platform.isAndroid) return;
    WidgetsBinding.instance.addObserver(this);
    reminderChannel.setMethodCallHandler((call) async {
      if (call.method == 'routeChanged') await openNotificationEntry();
      if (call.method == 'settingsChanged' && mounted) {
        ref.invalidate(remindersProvider);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => openNotificationEntry(),
    );
  }

  @override
  void dispose() {
    if (Platform.isAndroid) {
      WidgetsBinding.instance.removeObserver(this);
      reminderChannel.setMethodCallHandler(null);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(remindersProvider);
      ref.invalidate(snapshotProvider);
    }
  }

  Future<void> openNotificationEntry() async {
    try {
      final route = await reminderChannel.invokeMethod<String>('takeRoute');
      if (route == null || !mounted) return;
      if (route == 'planner' || route == 'budgets') {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) =>
                route == 'planner' ? const PlannerPage() : const BudgetsPage(),
          ),
        );
        return;
      }
      final data = await ref.read(snapshotProvider.future);
      if (!mounted) return;
      if (route == 'food-report') {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => MealReport(wallets: data.wallets)),
        );
        return;
      }
      if (route == 'bills') {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => FinancePage(
              section: FinanceSection.bills,
              wallets: data.wallets,
            ),
          ),
        );
        return;
      }
      await entry(
        data.wallets,
        kind: switch (route) {
          'income' => EntryKind.income,
          'transfer' => EntryKind.transfer,
          _ => EntryKind.expense,
        },
        initialCategory: mealCategories[route],
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open the notification transaction.'),
          ),
        );
      }
    }
  }

  void openReminders() {
    Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const RemindersPage()));
  }

  void openHistory(List<LedgerRow> wallets) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => HistoryPage(wallets: wallets)),
    );
  }

  Future<bool> save(Future<void> Function(Ledger) action) async {
    try {
      await action(ref.read(ledgerProvider));
      if (mounted) ref.invalidate(snapshotProvider);
      await refreshQuickNotification();
      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not save. Check your inputs and available storage.',
            ),
          ),
        );
      }
      return false;
    }
  }

  Future<void> wallet([LedgerRow? row]) async {
    final draft = await showDialog<(String, String, int)>(
      context: context,
      builder: (_) => WalletForm(row: row),
    );
    if (draft != null && mounted) {
      await save(
        (store) => row == null
            ? store.addWallet(draft.$1, draft.$2, draft.$3)
            : store.editWallet(row['id'] as int, draft.$1, draft.$2),
      );
    }
  }

  Future<void> entry(
    List<LedgerRow> wallets, {
    EntryKind kind = EntryKind.expense,
    LedgerRow? row,
    String? initialCategory,
  }) async {
    if (entryOpen) return;
    entryOpen = true;
    try {
      await _entry(
        wallets,
        kind: kind,
        row: row,
        initialCategory: initialCategory,
      );
    } finally {
      entryOpen = false;
    }
  }

  Future<void> _entry(
    List<LedgerRow> wallets, {
    EntryKind kind = EntryKind.expense,
    LedgerRow? row,
    String? initialCategory,
  }) async {
    if (wallets.isEmpty) {
      await wallet();
      if (!mounted) return;
      wallets = (await ref.read(snapshotProvider.future)).wallets;
      if (wallets.isEmpty || !mounted) return;
    }
    if (kind == EntryKind.transfer && wallets.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create two wallets to transfer money.')),
      );
      return;
    }
    final customCategories = await ref.read(ledgerProvider).customCategories();
    if (!mounted) return;
    final recent = await ref.read(ledgerProvider).history();
    if (!mounted) return;
    final draft = await Navigator.of(context).push<Draft>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => EntryForm(
          wallets: wallets,
          start: kind,
          row: row,
          initialCategory: initialCategory,
          customCategories: customCategories,
          recent: recent,
        ),
      ),
    );
    if (draft != null && mounted) {
      final interval = draft.interval;
      if (interval != null) {
        await save((store) async {
          await store.createRecurring(
            kind: draft.kind,
            wallet: draft.wallet,
            amount: draft.amount,
            category: draft.category,
            note: draft.note,
            first: draft.date,
            interval: interval,
          );
          await store.postRecurring(DateTime.now());
        });
        return;
      }
      if (row == null) {
        final duplicate = await ref
            .read(ledgerProvider)
            .hasDuplicateEntry(
              kind: draft.kind,
              wallet: draft.wallet,
              amount: draft.amount,
              category: draft.category,
              date: draft.date,
              target: draft.target,
            );
        if (!mounted) return;
        if (duplicate) {
          final s = AppL10n.of(context);
          final proceed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(s.duplicateTitle),
              content: Text(s.duplicateBody),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(s.cancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(s.saveAnyway),
                ),
              ],
            ),
          );
          if (proceed != true || !mounted) return;
        }
      }
      final ok = await save(
        (store) => store.saveEntry(
          id: row?['id'] as int?,
          kind: draft.kind,
          wallet: draft.wallet,
          target: draft.target,
          amount: draft.amount,
          category: draft.category,
          note: draft.note,
          date: draft.date,
          receipt: draft.receipt,
        ),
      );
      if (ok && draft.kind == EntryKind.expense && mounted) {
        final limits = await ref.read(ledgerProvider).budgets(DateTime.now());
        if (!mounted) return;
        final hit = limits.where(
          (b) =>
              (b.category.isEmpty ||
                  draft.category == b.category ||
                  draft.category.startsWith('${b.category} / ')) &&
              (b.reached || b.nearLimit),
        );
        if (hit.isNotEmpty) {
          final s = AppL10n.of(context);
          final first = hit.first;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(first.reached ? s.budgetReached : s.budgetNear),
            ),
          );
        }
      }
    }
  }

  Future<void> delete(LedgerRow row) async {
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete transaction?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (agreed != true || !mounted) return;
    Uint8List? receipt;
    if (await save((store) async {
          receipt = await store.delete(row);
        }) &&
        mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Transaction deleted'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () =>
                save((store) => store.restore(row, receipt: receipt)),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppL10n.of(context);
    final snapshot = ref.watch(snapshotProvider);
    final upcoming = nextMealReminder(
      ref.watch(remindersProvider).valueOrNull,
      DateTime.now(),
    );
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: tab == 0
            ? MediaQuery.textScalerOf(context).scale(31) + 29
            : null,
        title: tab == 0
            ? Semantics(
                label: 'MoneyTrack, ${s.personalFinance.toLowerCase()}',
                excludeSemantics: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.personalFinance,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    Text.rich(
                      TextSpan(
                        text: 'Money',
                        children: [
                          TextSpan(
                            text: 'Track',
                            style: TextStyle(
                              color:
                                  Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? const Color(0xff10b981)
                                  : const Color(0xff047857),
                            ),
                          ),
                        ],
                      ),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              )
            : Text([s.home, s.wallets, s.add, s.reports, s.more][tab]),
        actions: [
          if (Theme.of(context).platform == TargetPlatform.android)
            IconButton(
              tooltip: s.reminders,
              icon: const Icon(
                Icons.notifications_outlined,
                color: Color(0xffeab308),
              ),
              onPressed: openReminders,
            ),
          IconButton(
            tooltip: s.settings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => widget.settings(context),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        height: MediaQuery.textScalerOf(context).scale(12) > 16 ? 76 : 64,
        selectedIndex: tab,
        onDestinationSelected: (value) {
          if (value == 2) {
            final data = snapshot.valueOrNull;
            if (data != null) entry(data.wallets);
          } else {
            setState(() {
              tab = value;
              if (tab == 3) reportsOpened = true;
            });
          }
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            label: s.home,
          ),
          NavigationDestination(
            icon: const Icon(Icons.account_balance_wallet_outlined),
            label: s.wallets,
          ),
          NavigationDestination(
            icon: const CircleAvatar(
              radius: 18,
              backgroundColor: Color(0xff047857),
              child: Icon(Icons.add, color: Colors.white),
            ),
            label: s.add,
          ),
          NavigationDestination(
            icon: const Icon(Icons.bar_chart_outlined),
            label: s.reports,
          ),
          NavigationDestination(
            icon: const Icon(Icons.more_horiz),
            label: s.more,
          ),
        ],
      ),
      body: snapshot.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: OutlinedButton(
            onPressed: () => ref.invalidate(snapshotProvider),
            child: const Text('Could not load finances. Retry'),
          ),
        ),
        data: (data) {
          final balance = data.wallets.fold(
            0,
            (sum, row) => sum + (row['balance'] as int),
          );
          final chart = WeeklyChart(amounts: data.week);
          final children = switch (tab) {
            1 => <Widget>[
              Card(
                color: Theme.of(context).colorScheme.secondaryContainer,
                child: ListTile(
                  leading: const TintedIcon(
                    Icons.account_balance_wallet_outlined,
                    Color(0xff059669),
                  ),
                  title: Text(s.t('Total wallet balance', 'මුළු පසුම්බි ශේෂය')),
                  subtitle: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      widget.hidden ? '••••' : lkr(balance),
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  trailing: IconButton(
                    tooltip: widget.hidden ? s.showBalance : s.hideBalance,
                    onPressed: widget.toggle,
                    icon: Icon(
                      widget.hidden
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: wallet,
                icon: const Icon(Icons.add),
                label: Text(s.t('New wallet', 'නව පසුම්බිය')),
              ),
              if (data.wallets.isEmpty) Text(s.addWalletPrompt),
              for (final row in data.wallets)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ListTile(
                          leading: TintedIcon(
                            walletIcon(row['type'] as String).$1,
                            walletIcon(row['type'] as String).$2,
                          ),
                          title: Text(row['name'] as String),
                          subtitle: Text(
                            '${row['type']} · ${widget.hidden ? '••••' : lkr(row['balance'] as int)}',
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Wrap(
                            spacing: 6,
                            children: [
                              TextButton.icon(
                                onPressed: () => wallet(row),
                                icon: const Icon(Icons.edit_outlined),
                                label: Text(s.editWallet),
                              ),
                              TextButton.icon(
                                onPressed: () =>
                                    Navigator.of(context).push<void>(
                                      MaterialPageRoute(
                                        builder: (_) => HistoryPage(
                                          wallets: data.wallets,
                                          initialWallet: row['id'] as int,
                                        ),
                                      ),
                                    ),
                                icon: const Icon(Icons.history),
                                label: Text(s.history),
                              ),
                            ],
                          ),
                        ),
                        if (!widget.hidden &&
                            (row['reserved'] as int? ?? 0) > 0)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: Text(
                              "${lkr(row['reserved'] as int)} reserved",
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
            4 => _more(context, s, data.wallets),
            3 => <Widget>[],
            _ => <Widget>[
              BalancePanel(
                balance: balance,
                income: data.income,
                expense: data.expense,
                hidden: widget.hidden,
                toggle: widget.toggle,
              ),
              QuickActions(
                actions: [
                  (
                    label: s.income,
                    icon: Icons.add_rounded,
                    color: const Color(0xff059669),
                    onTap: () => entry(data.wallets, kind: EntryKind.income),
                  ),
                  (
                    label: s.expense,
                    icon: Icons.remove_rounded,
                    color: Theme.of(context).colorScheme.error,
                    onTap: () => entry(data.wallets, kind: EntryKind.expense),
                  ),
                  (
                    label: s.transfer,
                    icon: Icons.swap_horiz_rounded,
                    color: const Color(0xff2563eb),
                    onTap: () => entry(data.wallets, kind: EntryKind.transfer),
                  ),
                  (
                    label: s.savings,
                    icon: Icons.savings_outlined,
                    color: const Color(0xffeab308),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(builder: (_) => const SavingsPage()),
                    ),
                  ),
                ],
              ),
              if (Theme.of(context).platform == TargetPlatform.android)
                Card(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xff352900)
                      : const Color(0xfffff4cf),
                  child: ListTile(
                    dense: true,
                    leading: const ActionTileIcon(
                      icon: Icons.restaurant_rounded,
                      color: Color(0xffeab308),
                    ),
                    title: Text(
                      upcoming == null ? s.reminders : s.nextMeal,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      upcoming == null
                          ? s.t(
                              'Manage your meal schedule',
                              'ආහාර කාලසටහන කළමනාකරණය කරන්න',
                            )
                          : '${upcoming.title} at ${TimeOfDay.fromDateTime(upcoming.when).format(context)}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: openReminders,
                  ),
                ),
              Text(
                s.t('Expenses (last 7 days)', 'වියදම් (පසුගිය දින 7)'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              chart,
              _HomeHighlights(hidden: widget.hidden),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.recentTransactions,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  TextButton(
                    onPressed: () => openHistory(data.wallets),
                    child: Text(s.t('See all', 'සියල්ල බලන්න')),
                  ),
                ],
              ),
              if (data.entries.isEmpty)
                Text(
                  s.t(
                    'Your transactions will appear here.',
                    'ඔබගේ ගනුදෙනු මෙහි දිස්වනු ඇත.',
                  ),
                ),
              for (final row in data.entries)
                Card(
                  child: ListTile(
                    leading: TintedIcon(
                      categoryIcon(row['category'] as String).$1,
                      categoryIcon(row['category'] as String).$2,
                    ),
                    title: Text(s.category(row['category'] as String)),
                    subtitle: Text(lkr(row['amount'] as int)),
                    onTap: () => entry(
                      data.wallets,
                      kind: EntryKind.values.byName(row['kind'] as String),
                      row: row,
                    ),
                    trailing: IconButton(
                      tooltip: s.delete,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => delete(row),
                    ),
                  ),
                ),
            ],
          };
          return IndexedStack(
            index: tab == 3 ? 1 : 0,
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 660),
                  child: ListView.separated(
                    key: PageStorageKey('dashboard-tab-$tab'),
                    padding: EdgeInsets.all(tab == 0 ? 12 : 16),
                    itemCount: children.length,
                    itemBuilder: (_, index) => children[index],
                    separatorBuilder: (_, _) =>
                        SizedBox(height: tab == 0 ? 6 : 10),
                  ),
                ),
              ),
              if (reportsOpened)
                SpendingReport(wallets: data.wallets, embedded: true),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _more(BuildContext context, S s, List<LedgerRow> wallets) {
    const green = Color(0xff059669);
    const blue = Color(0xff2563eb);
    const gold = Color(0xffeab308);
    const purple = Color(0xff8b5cf6);
    const pink = Color(0xffec4899);
    void open(Widget page) => Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => page));
    MenuItem item(String label, IconData icon, Color color, Widget page) =>
        (label: label, icon: icon, color: color, open: () => open(page));
    return [
      menuGroup(context, s.t('Financial Management', 'මූල්‍ය කළමනාකරණය'), [
        item(
          s.debts,
          Icons.account_balance_outlined,
          blue,
          FinancePage(section: FinanceSection.debts, wallets: wallets),
        ),
        item(
          s.bills,
          Icons.receipt_long_outlined,
          gold,
          FinancePage(section: FinanceSection.bills, wallets: wallets),
        ),
        item(
          s.splitExpense,
          Icons.call_split,
          purple,
          FinancePage(section: FinanceSection.split, wallets: wallets),
        ),
        item(
          s.categories,
          Icons.category_outlined,
          pink,
          OrganizationPage(
            section: OrganizationSection.categories,
            title: s.categories,
          ),
        ),
        item(
          s.recurring,
          Icons.repeat,
          blue,
          OrganizationPage(
            section: OrganizationSection.recurring,
            title: s.recurring,
          ),
        ),
        item(s.savings, Icons.savings_outlined, gold, const SavingsPage()),
      ]),
      menuGroup(
        context,
        s.t('Planning and Daily Life', 'සැලසුම් සහ දෛනික ජීවිතය'),
        [
          item(
            s.t('Daily planner', 'දෛනික සැලසුම'),
            Icons.event_note_outlined,
            green,
            const PlannerPage(),
          ),
          item(
            s.t('Expense templates', 'වියදම් අච්චු'),
            Icons.flash_on_outlined,
            gold,
            TemplatesPage(wallets: wallets),
          ),
          item(s.budgets, Icons.pie_chart_outline, purple, const BudgetsPage()),
          item(
            s.shoppingList,
            Icons.shopping_cart_outlined,
            blue,
            OrganizationPage(
              section: OrganizationSection.shopping,
              title: s.shoppingList,
            ),
          ),
          item(
            s.wishList,
            Icons.favorite_border,
            pink,
            OrganizationPage(
              section: OrganizationSection.wishlist,
              title: s.wishList,
            ),
          ),
          item(
            s.reminders,
            Icons.notifications_outlined,
            gold,
            const RemindersPage(),
          ),
        ],
      ),
      menuGroup(context, s.t('Reports and Tools', 'වාර්තා සහ මෙවලම්'), [
        (
          label: s.reports,
          icon: Icons.bar_chart_outlined,
          color: green,
          open: () => setState(() {
            tab = 3;
            reportsOpened = true;
          }),
        ),
        (
          label: s.history,
          icon: Icons.history,
          color: blue,
          open: () => openHistory(wallets),
        ),
      ]),
      menuGroup(context, s.t('Security and Settings', 'ආරක්ෂාව සහ සැකසුම්'), [
        (
          label: s.settings,
          icon: Icons.settings_outlined,
          color: purple,
          open: () => widget.settings(context),
        ),
      ]),
    ];
  }
}

final homeHighlightsProvider = FutureProvider.autoDispose((ref) async {
  ref.watch(snapshotProvider);
  final ledger = ref.watch(ledgerProvider);
  final now = DateTime.now();
  final today = await ledger.spendingReport(now, now);
  final budgets = await ledger.budgets(now);
  final bills = await ledger.bills();
  return (
    spent: today.expense,
    budget: budgets
        .where(
          (row) => row.period == BudgetPeriod.monthly && row.category.isEmpty,
        )
        .firstOrNull,
    bill: bills.where((row) => row['active'] == 1).firstOrNull,
  );
});

class _HomeHighlights extends ConsumerWidget {
  const _HomeHighlights({required this.hidden});
  final bool hidden;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(homeHighlightsProvider).valueOrNull;
    if (data == null) return const SizedBox.shrink();
    final s = AppL10n.of(context);
    final budget = data.budget;
    final bill = data.bill;
    return Card(
      child: Column(
        children: [
          ListTile(
            dense: true,
            leading: const TintedIcon(Icons.today_outlined, Color(0xff2563eb)),
            title: Text(s.t('Today’s expenses', 'අද වියදම්')),
            subtitle: Text(hidden ? '••••' : lkr(data.spent)),
          ),
          if (budget != null)
            ListTile(
              dense: true,
              leading: const TintedIcon(
                Icons.pie_chart_outline,
                Color(0xff059669),
              ),
              title: Text(s.t('Monthly budget', 'මාසික අයවැය')),
              subtitle: hidden
                  ? null
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${lkr(budget.spent)} / ${lkr(budget.limit)}'),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                          value: (budget.spent / budget.limit).clamp(0.0, 1.0),
                        ),
                      ],
                    ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const BudgetsPage()),
              ),
            ),
          if (bill != null)
            ListTile(
              dense: true,
              leading: const TintedIcon(
                Icons.event_note_outlined,
                Color(0xffeab308),
              ),
              title: Text(s.t('Upcoming bill', 'ඉදිරි බිල්පත')),
              subtitle: Text(
                hidden
                    ? '${bill['next_due']}'
                    : "${bill['title']} · ${bill['next_due']}",
              ),
            ),
        ],
      ),
    );
  }
}

class WeeklyChart extends StatelessWidget {
  const WeeklyChart({super.key, required this.amounts});
  final List<int> amounts;

  @override
  Widget build(BuildContext context) {
    final peak = amounts.fold(
      1,
      (max, value) => value.abs() > max ? value.abs() : max,
    );
    final now = DateTime.now();
    const colors = [Color(0xff2563eb), Color(0xff059669), Color(0xffeab308)];
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            for (final (index, amount) in amounts.indexed)
              Expanded(
                child: Tooltip(
                  message: lkr(amount),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 44,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            width: 12,
                            height: 2 + 42 * amount.abs() / peak,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(6),
                              color: colors[amount < 0 ? 2 : index % 2],
                            ),
                          ),
                        ),
                      ),
                      Text(
                        MaterialLocalizations.of(
                          context,
                        ).narrowWeekdays[DateTime(
                              now.year,
                              now.month,
                              now.day - 6 + index,
                            ).weekday %
                            7],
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

class WalletForm extends StatefulWidget {
  const WalletForm({super.key, this.row});
  final LedgerRow? row;
  @override
  State<WalletForm> createState() => _WalletFormState();
}

class _WalletFormState extends State<WalletForm> {
  final form = GlobalKey<FormState>();
  String name = '';
  int opening = 0;
  late int type = widget.row?['type'] == 'Bank' ? 1 : 0;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.row == null ? 'New wallet' : 'Edit wallet'),
    content: Form(
      key: form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: widget.row?['name'] as String?,
              decoration: const InputDecoration(labelText: 'Wallet name'),
              maxLength: 60,
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Enter a name' : null,
              onSaved: (value) => name = value!.trim(),
            ),
            DropdownButtonFormField<int>(
              initialValue: type,
              decoration: const InputDecoration(labelText: 'Type'),
              items: options(['Cash', 'Bank']),
              onChanged: (value) => type = value!,
            ),
            if (widget.row == null)
              TextFormField(
                decoration: const InputDecoration(
                  labelText: 'Opening balance (LKR)',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: (value) =>
                    (value ?? '').trim().isEmpty || parseMinor(value!) != null
                    ? null
                    : 'Enter a valid amount',
                onSaved: (value) => opening = parseMinor(value ?? '') ?? 0,
              ),
          ],
        ),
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
          Navigator.pop(context, (name, type == 0 ? 'Cash' : 'Bank', opening));
        },
        child: const Text('Save'),
      ),
    ],
  );
}

typedef Draft = ({
  EntryKind kind,
  int wallet,
  int? target,
  int amount,
  String category,
  String note,
  DateTime date,
  RepeatInterval? interval,
  Uint8List? receipt,
});

class EntryForm extends StatefulWidget {
  const EntryForm({
    super.key,
    required this.wallets,
    required this.start,
    this.row,
    this.initialCategory,
    this.customCategories = const [],
    this.recent = const [],
  });
  final List<LedgerRow> wallets;
  final EntryKind start;
  final LedgerRow? row;
  final String? initialCategory;
  final List<LedgerRow> customCategories;
  final List<LedgerRow> recent;
  @override
  State<EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<EntryForm> {
  final form = GlobalKey<FormState>();
  late final amountInput = TextEditingController(
    text: widget.row == null ? '' : minorInput(widget.row!['amount'] as int),
  );
  late EntryKind kind = widget.start;
  late int wallet =
      (widget.row?['wallet'] ?? widget.wallets.first['id']) as int;
  late int? target = widget.row?['target'] as int?;
  late String? category =
      widget.row?['category'] as String? ?? widget.initialCategory;
  late DateTime date = widget.row == null
      ? DateTime.now()
      : DateTime.fromMillisecondsSinceEpoch(widget.row!['occurred'] as int);
  int amount = 0;
  RepeatInterval? interval;
  String note = '';
  Uint8List? attachment;
  bool choosingReceipt = false;
  bool submitting = false;

  @override
  void dispose() {
    amountInput.dispose();
    super.dispose();
  }

  Future<void> _pickReceipt() async {
    setState(() => choosingReceipt = true);
    try {
      final file = await protectedFiles.invokeMethod<Uint8List>('receipt');
      if (mounted && file != null) setState(() => attachment = file);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Could not open receipt')));
      }
    } finally {
      if (mounted) setState(() => choosingReceipt = false);
    }
  }

  void _key(String key) {
    final text = amountInput.text;
    if (key == '⌫') {
      amountInput.text = text.isEmpty
          ? text
          : text.substring(0, text.length - 1);
    } else if (key == '=') {
      final total = calculatorMinor(text);
      if (total != null) amountInput.text = minorInput(total);
    } else if (text.length < 26) {
      amountInput.text += key;
    }
  }

  Widget _keypad() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final row in ['789÷', '456×', '123−', '0.⌫+'])
        Row(
          children: [
            for (final key in row.split(''))
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: OutlinedButton(
                    onPressed: () => _key(key),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                    ),
                    child: Text(key),
                  ),
                ),
              ),
          ],
        ),
      OutlinedButton(onPressed: () => _key('='), child: const Text('=')),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final s = AppL10n.of(context);
    final categories = {
      ...(kind == EntryKind.income ? incomeCategories : expenseCategories),
      for (final row in widget.customCategories)
        if (row['kind'] == kind.name) row['name'] as String,
      ?category,
    };
    final wallets = [
      for (final item in widget.wallets)
        DropdownMenuItem<int>(
          value: item['id'] as int,
          child: Text(item['name'] as String, overflow: TextOverflow.ellipsis),
        ),
    ];
    final recent = {
      for (final row in widget.recent)
        if (row['kind'] == kind.name &&
            row['reversed_at'] == null &&
            categories.contains(row['category']))
          row['category'] as String,
    }.take(4);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: MediaQuery.textScalerOf(context).scale(20) > 26
            ? 80
            : kToolbarHeight,
        title: Text(
          widget.row == null ? s.newTransaction : s.editTransaction,
          maxLines: 2,
        ),
      ),
      body: SafeArea(
        child: Form(
          key: form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final item in EntryKind.values)
                      if (item != EntryKind.transfer || wallets.length > 1)
                        ChoiceChip(
                          label: Text(s.entryKindLabel(item.name)),
                          selected: item == kind,
                          onSelected: (selected) {
                            if (!selected || kind == item) return;
                            setState(() {
                              kind = item;
                              category = null;
                              if (kind != EntryKind.expense) attachment = null;
                              if (kind == EntryKind.transfer) {
                                interval = null;
                                if (date.isAfter(DateTime.now())) {
                                  date = DateTime.now();
                                }
                              }
                            });
                          },
                        ),
                  ],
                ),
                DropdownButtonFormField<int>(
                  initialValue: wallet,
                  items: wallets,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Wallet'),
                  onChanged: (value) => setState(() {
                    wallet = value!;
                    if (target == wallet) target = null;
                  }),
                ),
                if (kind == EntryKind.transfer)
                  DropdownButtonFormField<int>(
                    key: ValueKey(wallet),
                    initialValue: target,
                    isExpanded: true,
                    items: wallets
                        .where((option) => option.value != wallet)
                        .toList(),
                    decoration: const InputDecoration(labelText: 'To wallet'),
                    validator: (value) =>
                        value == null ? 'Choose a wallet' : null,
                    onChanged: (value) => target = value,
                  )
                else
                  DropdownButtonFormField<String>(
                    key: ValueKey((kind, category)),
                    initialValue: category,
                    isExpanded: true,
                    items: [
                      for (final value in categories)
                        DropdownMenuItem(
                          value: value,
                          child: Row(
                            children: [
                              Icon(
                                categoryIcon(value).$1,
                                color: categoryIcon(value).$2,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  s.category(value),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    decoration: const InputDecoration(labelText: 'Category'),
                    validator: (value) =>
                        value == null ? 'Choose a category' : null,
                    onChanged: (value) => setState(() => category = value),
                  ),
                if (kind != EntryKind.transfer && recent.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final value in recent)
                        ActionChip(
                          label: Text(s.category(value)),
                          onPressed: () => setState(() => category = value),
                        ),
                    ],
                  ),
                TextFormField(
                  controller: amountInput,
                  decoration: const InputDecoration(labelText: 'Amount (LKR)'),
                  readOnly: true,
                  validator: (value) => (calculatorMinor(value ?? '') ?? 0) <= 0
                      ? 'Enter a positive amount'
                      : null,
                  onSaved: (value) => amount = calculatorMinor(value!)!,
                ),
                _keypad(),
                TextFormField(
                  initialValue: widget.row?['note'] as String?,
                  maxLength: 240,
                  decoration: const InputDecoration(labelText: 'Note'),
                  onSaved: (value) => note = value ?? '',
                ),
                if (widget.row == null && kind != EntryKind.transfer)
                  DropdownButtonFormField<RepeatInterval>(
                    decoration: const InputDecoration(labelText: 'Repeat'),
                    initialValue: interval,
                    items: [
                      const DropdownMenuItem(child: Text('None')),
                      for (final value in RepeatInterval.values)
                        DropdownMenuItem(value: value, child: Text(value.name)),
                    ],
                    onChanged: (value) => setState(() {
                      interval = value;
                      if (value != null) attachment = null;
                      if (value == null && date.isAfter(DateTime.now())) {
                        date = DateTime.now();
                      }
                    }),
                  ),
                if (Platform.isAndroid &&
                    kind == EntryKind.expense &&
                    interval == null)
                  OutlinedButton.icon(
                    onPressed: choosingReceipt ? null : _pickReceipt,
                    icon: const Icon(Icons.attach_file),
                    label: Text(
                      attachment == null
                          ? 'Attach receipt'
                          : 'Change selected receipt',
                    ),
                  ),
                OutlinedButton(
                  onPressed: () async {
                    final result = await showDatePicker(
                      context: context,
                      firstDate: DateTime(1900),
                      lastDate: interval == null || kind == EntryKind.transfer
                          ? DateTime.now()
                          : DateTime(2100),
                      initialDate:
                          kind == EntryKind.transfer &&
                              date.isAfter(DateTime.now())
                          ? DateTime.now()
                          : date,
                    );
                    if (result != null && mounted) {
                      setState(() => date = result);
                    }
                  },
                  child: Text(
                    MaterialLocalizations.of(context).formatMediumDate(date),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(s.cancel),
              ),
              FilledButton(
                onPressed: submitting || choosingReceipt
                    ? null
                    : () {
                        if (!form.currentState!.validate()) return;
                        form.currentState!.save();
                        submitting = true;
                        Navigator.pop(context, (
                          kind: kind,
                          wallet: wallet,
                          target: kind == EntryKind.transfer ? target : null,
                          category: kind == EntryKind.transfer
                              ? 'Transfer'
                              : category!,
                          amount: amount,
                          note: note,
                          date: date,
                          interval: kind == EntryKind.transfer
                              ? null
                              : interval,
                          receipt: attachment,
                        ));
                      },
                child: Text(s.save),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
