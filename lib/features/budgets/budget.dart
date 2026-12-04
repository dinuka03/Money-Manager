enum BudgetPeriod { daily, weekly, monthly }

({DateTime start, DateTime end}) budgetWindow(
  BudgetPeriod period,
  DateTime now,
) {
  final day = DateTime(now.year, now.month, now.day);
  return switch (period) {
    BudgetPeriod.daily => (
      start: day,
      end: DateTime(day.year, day.month, day.day + 1),
    ),
    BudgetPeriod.weekly => (
      start: DateTime(day.year, day.month, day.day - day.weekday + 1),
      end: DateTime(day.year, day.month, day.day - day.weekday + 8),
    ),
    BudgetPeriod.monthly => (
      start: DateTime(day.year, day.month),
      end: DateTime(day.year, day.month + 1),
    ),
  };
}

class BudgetUsage {
  const BudgetUsage({
    required this.period,
    required this.category,
    required this.limit,
    required this.spent,
  });

  final BudgetPeriod period;
  final String category;
  final int limit;
  final int spent;

  int get remaining => limit - spent;
  bool get reached => spent >= limit;
  bool get nearLimit => spent >= (limit * 4 + 4) ~/ 5;
}
