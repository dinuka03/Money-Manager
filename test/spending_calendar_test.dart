import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/organization/spending_calendar.dart';

void main() {
  test('calendar preserves leap days and locale week starts', () {
    final leap = monthCells(DateTime(2024, 2), 0);
    expect(leap.length, 35);
    expect(leap.indexOf(DateTime(2024, 2)), 4);
    expect(leap.whereType<DateTime>().last, DateTime(2024, 2, 29));
    expect(monthCells(DateTime(2024, 2), 1).indexOf(DateTime(2024, 2)), 3);
  });
}
