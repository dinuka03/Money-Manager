import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/ledger/money.dart';
import 'package:moneytrack/features/organization/report_charts.dart';

void main() {
  test('activity buckets include zero days and preserve net credits', () {
    final start = DateTime(2026, 12, 1);
    final end = DateTime(2026, 12, 3);
    final buckets = reportBuckets(DateTimeRange(start: start, end: end), [
      {'day': '2026-12-01', 'income': 111, 'total': 0},
      {'day': '2026-12-03', 'income': 0, 'total': -23},
    ]);
    expect(buckets.map((row) => row.income), [111, 0, 0]);
    expect(buckets.map((row) => row.expense), [0, 0, -23]);
    final year = reportBuckets(
      DateTimeRange(start: start, end: DateTime(2027, 11, 30)),
      [],
    );
    expect(year.length, lessThanOrEqualTo(8));
    expect(year.last.end, DateTime(2027, 11, 30));
  });

  test(
    'calculator rounds once to cents and rejects invalid or overflowed inputs',
    () {
      expect(calculatorMinor('12.34+0.06'), 1240);
      expect(calculatorMinor('0.01÷2'), 1);
      expect(calculatorMinor('1.15×2'), 230);
      expect(calculatorMinor('1÷0'), isNull);
      expect(calculatorMinor('9999999999.99+0.01'), isNull);
      expect(calculatorMinor('2−3'), isNull);
    },
  );
}
