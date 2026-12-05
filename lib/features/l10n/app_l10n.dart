import 'package:flutter/material.dart';

class AppL10n extends InheritedWidget {
  const AppL10n({super.key, required this.si, required super.child});

  final bool si;

  static S of(BuildContext context) {
    final widget = context.dependOnInheritedWidgetOfExactType<AppL10n>();
    return S(widget?.si ?? false);
  }

  @override
  bool updateShouldNotify(AppL10n oldWidget) => si != oldWidget.si;
}

class S {
  const S(this.si);

  final bool si;

  String t(String en, String sinhala) => si ? sinhala : en;

  // Navigation & Dashboard
  String get personalFinance => t('PERSONAL FINANCE', 'පුද්ගලික මූල්‍ය');
  String get home => t('Home', 'මුල් පිටුව');
  String get wallets => t('Wallets', 'පසුම්බි');
  String get add => t('Add', 'එක් කරන්න');
  String get reports => t('Reports', 'වාර්තා');
  String get more => t('More', 'තවත්');
  String get totalBalance => t('Total balance', 'මුළු ශේෂය');
  String get showBalance => t('Show balance', 'ශේෂය පෙන්වන්න');
  String get hideBalance => t('Hide balance', 'ශේෂය සඟවන්න');
  String get income => t('Income', 'ආදායම');
  String get expenses => t('Expenses', 'වියදම්');
  String get expense => t('Expense', 'වියදම');
  String get transfer => t('Transfer', 'හුවමාරුව');
  String get budgets => t('Budgets', 'අයවැය');
  String get savings => t('Savings', 'ඉතුරුම්');
  String get history => t('History', 'ඉතිහාසය');
  String get nextMeal => t('Next meal', 'ඊළඟ ආහාරය');
  String get sevenDayExpenses => t('7-day expenses', 'දින 7 වියදම්');
  String get recentTransactions => t('Recent transactions', 'මෑත ගනුදෙනු');
  String get noTransactions => t('No transactions yet.', 'තවම ගනුදෙනු නොමැත.');
  String get addWalletPrompt => t(
    'Add a wallet to start tracking.',
    'ආරම්භ කිරීමට පසුම්බියක් එක් කරන්න.',
  );
  String get noWallets => t('No wallets yet.', 'තවම පසුම්බි නොමැත.');
  String get addWallet => t('Add wallet', 'පසුම්බියක් එක් කරන්න');
  String get editWallet => t('Edit wallet', 'පසුම්බිය සංස්කරණය');
  String get newTransaction => t('New transaction', 'නව ගනුදෙනුව');
  String get editTransaction => t('Edit transaction', 'ගනුදෙනුව සංස්කරණය');

  // Common actions
  String get save => t('Save', 'සුරකින්න');
  String get saved => t('Saved', 'සුරකින ලදී');
  String get cancel => t('Cancel', 'අවලංගු කරන්න');
  String get close => t('Close', 'වසන්න');
  String get remove => t('Remove', 'ඉවත් කරන්න');
  String get stop => t('Stop', 'නවත්වන්න');
  String get retry => t('Retry', 'නැවත උත්සාහ කරන්න');
  String get reverse => t('Reverse', 'ආපසු හරවන්න');
  String get reversed => t('Reversed', 'ආපසු හරවන ලදී');
  String get undo => t('Undo', 'පෙර පරිදි');
  String get delete => t('Delete', 'මකන්න');
  String get search => t('Search', 'සොයන්න');
  String get all => t('All', 'සියල්ල');

  // Settings
  String get settings => t('Settings', 'සැකසුම්');
  String get language => t('Language', 'භාෂාව');
  String get system => t('System', 'පද්ධතිය');
  String get english => 'English';
  String get sinhala => 'සිංහල';
  String get theme => t('Theme', 'තේමාව');
  String get light => t('Light', 'ආලෝකය');
  String get dark => t('Dark', 'අඳුරු');
  String get accent => t('Accent', 'වර්ණය');
  String get green => t('Green', 'කොළ');
  String get blue => t('Blue', 'නිල්');
  String get gold => t('Gold', 'රන්වන්');
  String get reduceMotion => t('Reduce motion', 'චලන අඩු කරන්න');
  String get security => t('Security', 'ආරක්ෂාව');
  String get encryptedBackup => t('Encrypted backup', 'සංකේතනය කළ උපස්ථය');
  String get tagline => t(
    'Manage Money. Live Better.',
    'මුදල් කළමනාකරණය කරන්න. සතුටින් ජීවත් වන්න.',
  );

  // More menu
  String get reminders => t('Reminders', 'සිහිකැඳවීම්');
  String get mealReport => t('Meal and food report', 'ආහාර වාර්තාව');
  String get spendingReport => t('Spending report', 'වියදම් වාර්තාව');
  String get spendingCalendar => t('Spending calendar', 'වියදම් දින දර්ශනය');
  String get categories => t('Categories', 'ප්‍රවර්ග');
  String get recurring => t('Recurring transactions', 'පුනරාවර්තන ගනුදෙනු');
  String get shoppingList => t('Shopping list', 'සාප්පු ලැයිස්තුව');
  String get wishList => t('Wish list', 'පැතුම් ලැයිස්තුව');
  String get debts => t('Debts', 'ණය');
  String get bills => t('Bills and subscriptions', 'බිල්පත් සහ දායකත්ව');
  String get splitExpense => t('Split expense', 'වියදම් බෙදීම');
  String get checkForUpdates =>
      t('Check for updates', 'යාවත්කාලීන පරීක්ෂා කරන්න');

  // Validation & Duplicate detection
  String get duplicateTitle =>
      t('Similar transaction today', 'අද දින සමාන ගනුදෙනුවක්');
  String get duplicateBody => t(
    'An identical transaction was already recorded today. Save anyway?',
    'අද දින මීට සමාන ගනුදෙනුවක් දැනටමත් සටහන් කර ඇත. කෙසේ වෙතත් සුරකින්නද?',
  );
  String get saveAnyway => t('Save anyway', 'කෙසේ වෙතත් සුරකින්න');
  String get enterPositiveAmount =>
      t('Enter a positive amount', 'ධන අගයක් ඇතුළත් කරන්න');
  String get enterName => t('Enter a name', 'නමක් ඇතුළත් කරන්න');
  String get couldNotSave => t(
    'Could not save. Please retry.',
    'සුරැකීමට නොහැකි විය. නැවත උත්සාහ කරන්න.',
  );

  // Budgets & Planning
  String get setSpendingLimit => t('Set spending limit', 'වියදම් සීමාව සකසන්න');
  String get monthlyComparison => t('Monthly comparison', 'මාසික සංසන්දනය');
  String get thisMonth => t('This month', 'මෙම මාසය');
  String get lastMonth => t('Last month', 'පසුගිය මාසය');
  String get noSpendDays => t('No-spend days', 'වියදම් රහිත දින');
  String get budgetNotifications => t('Budget alerts', 'අයවැය අනතුරු ඇඟවීම්');
  String get budgetReached =>
      t('Spending limit reached', 'වියදම් සීමාවට ළඟා විය');
  String get budgetNear => t(
    'At least 80% of this budget is used',
    'මෙම අයවැයෙන් අවම වශයෙන් 80% ක් භාවිතා කර ඇත',
  );

  // Savings
  String get newGoal => t('New goal', 'නව ඉලක්කය');
  String get contribute => t('Contribute', 'දායක වන්න');
  String get withdraw => t('Withdraw', 'ආපසු ගන්න');
  String get targetDate => t('Target date', 'ඉලක්ක දිනය');
  String get reserveFromWallet =>
      t('Reserve from wallet (optional)', 'පසුම්බියෙන් වෙන් කරන්න (විකල්ප)');
  String get noWalletReservation =>
      t('No wallet link', 'පසුම්බි සම්බන්ධයක් නැත');
  String get sixMonthReport =>
      t('Six-month savings report', 'මාස හයක ඉතුරුම් වාර්තාව');
  String get recentMovements => t('Recent movements', 'මෑත චලනයන්');

  // Reversals
  String get confirmReversalTitle =>
      t('Reverse this record?', 'මෙම වාර්තාව ආපසු හරවන්නද?');
  String get confirmReversalBody => t(
    'The original record remains visible, and its effect is excluded from balances and reports.',
    'මුල් වාර්තාව දිගටම පවතින අතර එහි බලපෑම ශේෂයන්ගෙන් සහ වාර්තාවලින් ඉවත් කෙරේ.',
  );
  String get reversePayment => t('Reverse payment', 'ගෙවීම ආපසු හරවන්න');
  String get reverseSplitLine =>
      t('Reverse split line', 'බෙදුම් පේළිය ආපසු හරවන්න');
  String get reverseEntireSplit =>
      t('Reverse entire split', 'සම්පූර්ණ බෙදීම ආපසු හරවන්න');
  String get paymentHistory => t('Payment history', 'ගෙවීම් ඉතිහාසය');
  String get noPaymentsRecorded =>
      t('No payments recorded.', 'ගෙවීම් කිසිවක් සටහන් කර නොමැත.');

  // Category display helper (keeps canonical English keys in SQLite)
  String category(String key) {
    if (!si) return key;
    return _siCategories[key] ?? key;
  }

  String periodLabel(String period) => switch (period) {
    'daily' => t('Daily', 'දෛනික'),
    'weekly' => t('Weekly', 'සතිපතා'),
    'monthly' => t('Monthly', 'මාසික'),
    'once' => t('Once', 'එක් වරක්'),
    _ => period,
  };

  String entryKindLabel(String kind) => switch (kind) {
    'income' => income,
    'expense' => expense,
    'transfer' => transfer,
    _ => kind,
  };
}

const _siCategories = <String, String>{
  'Food and Drinks': 'ආහාර සහ පාන',
  'Food and Drinks / Breakfast': 'ආහාර සහ පාන / උදෑසන ආහාරය',
  'Food and Drinks / Lunch': 'ආහාර සහ පාන / දිවා ආහාරය',
  'Food and Drinks / Dinner': 'ආහාර සහ පාන / රාත්‍රී ආහාරය',
  'Food and Drinks / Snacks': 'ආහාර සහ පාන / කෙටි ආහාර',
  'Food and Drinks / Tea and Drinks': 'ආහාර සහ පාන / තේ සහ පාන',
  'Transport': 'ප්‍රවාහනය',
  'Transport / Bus': 'ප්‍රවාහනය / බස්',
  'Transport / Train': 'ප්‍රවාහනය / දුම්රිය',
  'Transport / Taxi': 'ප්‍රවාහනය / ටැක්සි',
  'Transport / Fuel': 'ප්‍රවාහනය / ඉන්ධන',
  'Transport / Parking': 'ප්‍රවාහනය / වාහන නැවැත්වීම',
  'Education': 'අධ්‍යාපනය',
  'Education / Course Fees': 'අධ්‍යාපනය / පාඨමාලා ගාස්තු',
  'Education / Books': 'අධ්‍යාපනය / පොත්',
  'Education / Printing': 'අධ්‍යාපනය / මුද්‍රණ',
  'Education / Stationery': 'අධ්‍යාපනය / ලිපි ද්‍රව්‍ය',
  'Education / Exam Fees': 'අධ්‍යාපනය / විභාග ගාස්තු',
  'Mobile and Internet': 'ජංගම සහ අන්තර්ජාල',
  'Accommodation': 'නවාතැන්',
  'Shopping': 'සාප්පු සවාරි',
  'Health': 'සෞඛ්‍යය',
  'Entertainment': 'විනෝදාස්වාදය',
  'Bills': 'බිල්පත්',
  'Family and Friends': 'පවුල සහ මිතුරන්',
  'Loans and Debts': 'ණය',
  'Other Expenses': 'වෙනත් වියදම්',
  'Salary': 'වැටුප',
  'Family Allowance': 'පවුල් දීමනාව',
  'Scholarship': 'ශිෂ්‍යත්වය',
  'Freelancing': 'නිදහස් සේවා',
  'Business': 'ව්‍යාපාර',
  'Gifts': 'තෑගි',
  'Other Income': 'වෙනත් ආදායම්',
  'Debt interest': 'ණය පොලිය',
};
