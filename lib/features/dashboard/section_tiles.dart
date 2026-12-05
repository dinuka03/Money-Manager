import 'package:flutter/material.dart';

class TintedIcon extends StatelessWidget {
  const TintedIcon(this.icon, this.color, {super.key});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final foreground = dark
        ? Color.lerp(color, Colors.white, 0.32)!
        : Color.lerp(color, const Color(0xff111827), 0.26)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.21 : 0.13),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Icon(icon, color: foreground, size: 20),
      ),
    );
  }
}

typedef MenuItem = ({
  String label,
  IconData icon,
  Color color,
  VoidCallback open,
});

Widget menuGroup(BuildContext context, String title, List<MenuItem> items) =>
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 5),
          child: Text(title, style: Theme.of(context).textTheme.titleSmall),
        ),
        Card(
          child: Column(
            children: [
              for (final (index, item) in items.indexed) ...[
                if (index != 0) const Divider(height: 1, indent: 60),
                ListTile(
                  leading: TintedIcon(item.icon, item.color),
                  title: Text(item.label),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: item.open,
                ),
              ],
            ],
          ),
        ),
      ],
    );

(IconData, Color) categoryIcon(String category) =>
    switch (category.split(' / ').first) {
      'Food and Drinks' ||
      'Breakfast' ||
      'Lunch' ||
      'Dinner' => (Icons.restaurant_outlined, const Color(0xff059669)),
      'Transport' => (Icons.directions_bus_outlined, const Color(0xff2563eb)),
      'Shopping' => (Icons.shopping_bag_outlined, const Color(0xffec4899)),
      'Bills' => (Icons.receipt_long_outlined, const Color(0xff8b5cf6)),
      'Salary' => (Icons.payments_outlined, const Color(0xff059669)),
      'Transfer' => (Icons.swap_horiz, const Color(0xff2563eb)),
      _ => (Icons.category_outlined, const Color(0xff8b5cf6)),
    };

(IconData, Color) walletIcon(String kind) => switch (kind) {
  'Cash' => (Icons.payments_outlined, const Color(0xff059669)),
  'Card' => (Icons.credit_card_outlined, const Color(0xff8b5cf6)),
  'Savings' => (Icons.savings_outlined, const Color(0xffeab308)),
  _ => (Icons.account_balance_outlined, const Color(0xff2563eb)),
};
