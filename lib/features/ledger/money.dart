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
