import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/ledger/money.dart';

void main() {
  test('parses rupees without floating point rounding', () {
    expect(parseMinor('10.1'), 1010);
    expect(parseMinor(' 0.01 '), 1);
    expect(parseMinor('9999999999.99'), maxMinor);
  });

  test('rejects values outside the accepted decimal syntax', () {
    for (final value in ['1.001', '-5', '5e3', 'NaN', '', '10000000000']) {
      expect(parseMinor(value), isNull);
    }
  });

  test('formats negative and fractional balances', () {
    expect(lkr(-101), '-Rs. 1.01');
    expect(lkr(0), 'Rs. 0.00');
    expect(lkr(2350000), 'Rs. 23,500.00');
    expect(minorInput(101), '1.01');
  });
}
