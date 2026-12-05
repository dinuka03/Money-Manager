const maxMinor = 999999999999;

int? parseMinor(String input) {
  final match = RegExp(
    r'^(\d{1,10})(?:\.(\d{1,2}))?$',
  ).firstMatch(input.trim());
  if (match == null) return null;
  return int.parse(match[1]!) * 100 +
      int.parse((match[2] ?? '').padRight(2, '0'));
}

String minorInput(int amount) {
  final absolute = amount.abs();
  return '${amount < 0 ? '-' : ''}${absolute ~/ 100}.${(absolute % 100).toString().padLeft(2, '0')}';
}

final _digitGroups = RegExp(r'\B(?=(\d{3})+\b)');

String lkr(int amount) {
  final parts = minorInput(amount.abs()).split('.');
  final whole = parts.first.replaceAll(_digitGroups, ',');
  return '${amount < 0 ? '-' : ''}Rs. $whole.${parts.last}';
}

int? calculatorMinor(String input) {
  final plain = parseMinor(input);
  if (plain != null) return plain;
  final expression = RegExp(
    r'^([0-9.]+)\s*([+−×÷-])\s*([0-9.]+)$',
  ).firstMatch(input.trim());
  if (expression == null) return null;
  final left = parseMinor(expression[1]!);
  final right = parseMinor(expression[3]!);
  if (left == null || right == null) return null;
  final a = BigInt.from(left);
  final b = BigInt.from(right);
  final hundred = BigInt.from(100);
  final two = BigInt.from(2);
  final value = switch (expression[2]) {
    '+' => a + b,
    '−' || '-' => a - b,
    '×' => (a * b + hundred ~/ two) ~/ hundred,
    '÷' when b != BigInt.zero => (a * hundred + b ~/ two) ~/ b,
    _ => -BigInt.one,
  };
  return value < BigInt.zero || value > BigInt.from(maxMinor)
      ? null
      : value.toInt();
}
