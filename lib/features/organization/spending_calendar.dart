import 'package:flutter/material.dart';

import '../ledger/money.dart';

List<DateTime?> monthCells(DateTime month, int firstWeekday) {
  final first = DateTime(month.year, month.month);
  final leading = (first.weekday % 7 - firstWeekday + 7) % 7;
  final days = DateUtils.getDaysInMonth(month.year, month.month);
  return List.generate(((leading + days + 6) ~/ 7) * 7, (index) {
    final day = index - leading + 1;
    return day < 1 || day > days
        ? null
        : DateTime(month.year, month.month, day);
  });
}

class SpendingCalendar extends StatelessWidget {
  const SpendingCalendar({
    super.key,
    required this.range,
    required this.totals,
    this.income = const {},
    this.due = const {},
    this.selected,
    this.onSelected,
  });

  final DateTimeRange range;
  final Map<DateTime, int> totals;
  final Map<DateTime, int> income;
  final Set<DateTime> due;
  final DateTime? selected;
  final ValueChanged<DateTime>? onSelected;

  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final first = local.firstDayOfWeekIndex;
    final cells = monthCells(range.start, first);
    final peak = totals.values.fold<int>(
      1,
      (max, value) => value > max ? value : max,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            Text(
              local.formatMonthYear(range.start),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (var index = 0; index < 7; index++)
                  Expanded(
                    child: Center(
                      child: Text(local.narrowWeekdays[(first + index) % 7]),
                    ),
                  ),
              ],
            ),
            for (var row = 0; row < cells.length; row += 7)
              Row(
                children: [
                  for (final date in cells.skip(row).take(7))
                    Expanded(
                      child:
                          date == null ||
                              date.isBefore(DateUtils.dateOnly(range.start)) ||
                              date.isAfter(range.end)
                          ? const SizedBox(height: 46)
                          : Tooltip(
                              message:
                                  '${local.formatFullDate(date)} · ${lkr(totals[date] ?? 0)}',
                              child: InkWell(
                                onTap: onSelected == null
                                    ? null
                                    : () => onSelected!(date),
                                borderRadius: BorderRadius.circular(10),
                                child: Ink(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    border: DateUtils.isSameDay(date, selected)
                                        ? Border.all(
                                            color: colors.primary,
                                            width: 2,
                                          )
                                        : DateUtils.isSameDay(
                                            date,
                                            DateTime.now(),
                                          )
                                        ? Border.all(color: colors.outline)
                                        : null,
                                    color: (totals[date] ?? 0) > 0
                                        ? colors.primary.withValues(
                                            alpha:
                                                0.08 +
                                                0.22 *
                                                    (totals[date] ?? 0) /
                                                    peak,
                                          )
                                        : null,
                                  ),
                                  child: Column(
                                    children: [
                                      const SizedBox(height: 6),
                                      Text('${date.day}'),
                                      const SizedBox(height: 2),
                                      SizedBox(
                                        height: 5,
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            if ((income[date] ?? 0) != 0)
                                              const Icon(
                                                Icons.circle,
                                                size: 5,
                                                color: Color(0xff059669),
                                              ),
                                            if ((totals[date] ?? 0) != 0)
                                              const Icon(
                                                Icons.circle,
                                                size: 5,
                                                color: Color(0xff2563eb),
                                              ),
                                            if (due.contains(date))
                                              const Icon(
                                                Icons.circle,
                                                size: 5,
                                                color: Color(0xffeab308),
                                              ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                    ),
                ],
              ),
            const Padding(
              padding: EdgeInsets.all(6),
              child: Wrap(
                spacing: 8,
                children: [
                  Text(
                    '● Income',
                    style: TextStyle(color: Color(0xff059669)),
                  ),
                  Text(
                    '● Expenses',
                    style: TextStyle(color: Color(0xff2563eb)),
                  ),
                  Text(
                    '● Due dates',
                    style: TextStyle(color: Color(0xffa16207)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
