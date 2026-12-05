import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../ledger/ledger.dart';
import '../ledger/money.dart';

typedef ReportBucket = ({
  DateTime start,
  DateTime end,
  int income,
  int expense,
});

List<ReportBucket> reportBuckets(DateTimeRange range, List<LedgerRow> rows) {
  final start = DateUtils.dateOnly(range.start);
  final end = DateUtils.dateOnly(range.end);
  final days =
      DateTime.utc(
        end.year,
        end.month,
        end.day,
      ).difference(DateTime.utc(start.year, start.month, start.day)).inDays +
      1;
  final step = (days / 8).ceil().clamp(1, days);
  final totals = {for (final row in rows) row['day'] as String: row};
  return [
    for (var offset = 0; offset < days; offset += step)
      (() {
        final first = DateTime(start.year, start.month, start.day + offset);
        final length = math.min(step, days - offset);
        var income = 0;
        var expense = 0;
        for (var index = 0; index < length; index++) {
          final day = DateTime(first.year, first.month, first.day + index);
          final row = totals[financialDay(day)];
          income += row?['income'] as int? ?? 0;
          expense += row?['total'] as int? ?? 0;
        }
        return (
          start: first,
          end: DateTime(first.year, first.month, first.day + length - 1),
          income: income,
          expense: expense,
        );
      })(),
  ];
}

class ActivityBars extends StatefulWidget {
  const ActivityBars({super.key, required this.buckets});
  final List<ReportBucket> buckets;

  @override
  State<ActivityBars> createState() => _ActivityBarsState();
}

class _ActivityBarsState extends State<ActivityBars> {
  late int selected = widget.buckets.length - 1;

  @override
  Widget build(BuildContext context) {
    final buckets = widget.buckets;
    final peak = buckets.fold<int>(
      1,
      (value, row) =>
          math.max(value, math.max(row.income.abs(), row.expense.abs())),
    );
    final negative = buckets.any((row) => row.income < 0 || row.expense < 0);
    final format = MaterialLocalizations.of(context);
    final current = buckets[selected.clamp(0, buckets.length - 1)];
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final green = Color(dark ? 0xff10b981 : 0xff059669);
    final blue = Color(dark ? 0xff60a5fa : 0xff2563eb);
    final height = negative ? 126.0 : 104.0;
    final baseline = negative ? height / 2 : height - 2;
    final barWidth = buckets.length > 5 ? 7.0 : 11.0;
    final radius = BorderRadius.circular(5);
    double barHeight(int amount) => amount == 0
        ? 0
        : math.max(
            2.0,
            amount.abs() / peak * (negative ? baseline - 2 : baseline),
          );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Income and expenses',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(lkr(peak), style: Theme.of(context).textTheme.labelSmall),
            SizedBox(
              height: height,
              child: Stack(
                children: [
                  for (final y in [
                    1.0,
                    baseline / 2,
                    baseline,
                    if (negative) height - 1,
                  ])
                    Positioned(
                      top: y,
                      left: 0,
                      right: 0,
                      child: Divider(height: 1, color: colors.outlineVariant),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (index, point) in buckets.indexed)
                        Expanded(
                          child: Semantics(
                            button: true,
                            selected: selected == index,
                            label:
                                '${format.formatShortDate(point.start)}. Income ${lkr(point.income)}. Expenses ${lkr(point.expense)}.',
                            child: InkWell(
                              onTap: () => setState(() => selected = index),
                              child: Align(
                                child: SizedBox(
                                  width: barWidth * 2 + 3,
                                  height: height,
                                  child: Stack(
                                    children: [
                                      for (final (series, amount, color) in [
                                        (0, point.income, green),
                                        (1, point.expense, blue),
                                      ])
                                        Positioned(
                                          top: amount < 0
                                              ? baseline
                                              : baseline - barHeight(amount),
                                          left: (barWidth + 3) * series,
                                          width: barWidth,
                                          child: Container(
                                            height: barHeight(amount),
                                            decoration: BoxDecoration(
                                              color: color,
                                              borderRadius: radius,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Text(
              negative ? '${lkr(-peak)}    ·    Zero ${lkr(0)}' : lkr(0),
              style: Theme.of(context).textTheme.labelSmall,
            ),
            const SizedBox(height: 8),
            Text(
              '${format.formatShortDate(current.start)} – ${format.formatShortDate(current.end)}',
            ),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                Text(
                  '● Income ${lkr(current.income)}',
                  style: TextStyle(
                    color: dark ? green : const Color(0xff047857),
                  ),
                ),
                Text(
                  '● Expenses ${lkr(current.expense)}',
                  style: TextStyle(color: blue),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class CategoryDonut extends StatelessWidget {
  const CategoryDonut({super.key, required this.rows, required this.open});
  final List<LedgerRow> rows;
  final ValueChanged<String> open;

  @override
  Widget build(BuildContext context) {
    const palette = [
      Color(0xff059669),
      Color(0xff2563eb),
      Color(0xffeab308),
      Color(0xff8b5cf6),
      Color(0xffec4899),
      Color(0xffdc2626),
    ];
    final positive = rows.where((row) => (row['total'] as int) > 0).toList();
    final total = positive.fold<int>(
      0,
      (sum, row) => sum + (row['total'] as int),
    );
    final fractions = [
      for (final row in positive) (row['total'] as int) / total,
    ];
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: const Text('Spending by category'),
            subtitle: const Text(
              'Percentages use positive net categories. Credits appear below.',
            ),
          ),
          Center(
            child: GestureDetector(
              onTapUp: total == 0
                  ? null
                  : (event) {
                      final point = event.localPosition - const Offset(84, 84);
                      if (point.distance < 53 || point.distance > 84) return;
                      final angle =
                          (math.atan2(point.dy, point.dx) +
                              math.pi / 2 +
                              2 * math.pi) %
                          (2 * math.pi);
                      var sum = 0.0;
                      for (final (index, value) in fractions.indexed) {
                        sum += value;
                        if (angle <= sum * 2 * math.pi) {
                          open(positive[index]['category'] as String);
                          return;
                        }
                      }
                    },
              child: CustomPaint(
                painter: _Donut(
                  fractions,
                  palette,
                  Theme.of(context).colorScheme.outlineVariant,
                ),
                child: SizedBox(
                  width: 168,
                  height: 168,
                  child: Center(
                    child: SizedBox(
                      width: 100,
                      child: Text(
                        lkr(total),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          for (final (index, row)
              in rows.where((item) => item['total'] != 0).indexed)
            ListTile(
              leading: Icon(
                Icons.label_outline,
                color: palette[index % palette.length],
              ),
              title: Text(row['category'] as String),
              subtitle: Text(
                (row['total'] as int) > 0
                    ? '${lkr(row['total'] as int)} · ${((row['total'] as int) * 100 / total).toStringAsFixed(1)}%'
                    : '${lkr(row['total'] as int)} · Net credit',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => open(row['category'] as String),
            ),
        ],
      ),
    );
  }
}

class _Donut extends CustomPainter {
  const _Donut(this.fractions, this.palette, this.track);
  final List<double> fractions;
  final List<Color> palette;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final oval = Rect.fromCircle(center: size.center(Offset.zero), radius: 70);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 20;
    canvas.drawOval(oval, paint..color = track);
    var start = -math.pi / 2;
    for (final (index, portion) in fractions.indexed) {
      final sweep = portion * 2 * math.pi;
      canvas.drawArc(
        oval,
        start,
        sweep,
        false,
        paint..color = palette[index % palette.length],
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_Donut oldDelegate) =>
      fractions != oldDelegate.fractions || track != oldDelegate.track;
}
