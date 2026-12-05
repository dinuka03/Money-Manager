import 'package:flutter/material.dart';

import '../l10n/app_l10n.dart';
import '../ledger/money.dart';

class BalancePanel extends StatelessWidget {
  const BalancePanel({
    super.key,
    required this.balance,
    required this.income,
    required this.expense,
    required this.hidden,
    required this.toggle,
  });

  final int balance;
  final int income;
  final int expense;
  final bool hidden;
  final VoidCallback toggle;

  @override
  Widget build(BuildContext context) {
    final s = AppL10n.of(context);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final divider = theme.colorScheme.onSecondaryContainer.withValues(
      alpha: .15,
    );
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.totalBalance,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: hidden ? s.showBalance : s.hideBalance,
                  onPressed: toggle,
                  icon: Icon(
                    hidden
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 20,
                  ),
                ),
              ],
            ),
            Text(
              hidden ? '••••' : lkr(balance),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Divider(color: divider, height: 16),
            LayoutBuilder(
              builder: (context, space) {
                final metrics = [
                  _MonthlyMetric(
                    title: s.income,
                    amount: income,
                    accent: Color(dark ? 0xff10b981 : 0xff047857),
                  ),
                  _MonthlyMetric(
                    title: s.expenses,
                    amount: expense,
                    accent: Color(dark ? 0xffff9599 : 0xffb91c1c),
                  ),
                ];
                if (space.maxWidth <
                    MediaQuery.textScalerOf(context).scale(214)) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      metrics.first,
                      const SizedBox(height: 8),
                      metrics.last,
                    ],
                  );
                }
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: metrics.first),
                      VerticalDivider(width: 18, color: divider),
                      Expanded(child: metrics.last),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthlyMetric extends StatelessWidget {
  const _MonthlyMetric({
    required this.title,
    required this.amount,
    required this.accent,
  });

  final String title;
  final int amount;
  final Color accent;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: TextStyle(color: accent, fontWeight: FontWeight.w700),
      ),
      Text('This month', style: Theme.of(context).textTheme.labelSmall),
      const SizedBox(height: 3),
      Text(lkr(amount), style: const TextStyle(fontWeight: FontWeight.w800)),
    ],
  );
}

typedef DashboardAction = ({
  String label,
  IconData icon,
  Color color,
  VoidCallback onTap,
});

class QuickActions extends StatelessWidget {
  const QuickActions({super.key, required this.actions});

  final List<DashboardAction> actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, space) {
      final columns =
          space.maxWidth >= MediaQuery.textScalerOf(context).scale(288) ? 4 : 2;
      return Wrap(
        children: [
          for (final action in actions)
            SizedBox(
              width: space.maxWidth / columns,
              child: Semantics(
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: action.onTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        ActionTileIcon(icon: action.icon, color: action.color),
                        const SizedBox(height: 4),
                        Text(
                          action.label,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class ActionTileIcon extends StatelessWidget {
  const ActionTileIcon({super.key, required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Icon(
      icon,
      size: 24,
      color: ThemeData.estimateBrightnessForColor(color) == Brightness.dark
          ? Colors.white
          : const Color(0xff111827),
    ),
  );
}
