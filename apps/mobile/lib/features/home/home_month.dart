import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/money_format.dart';
import '../../core/privacy.dart';
import '../../core/theme/semantic_colors.dart';
import '../categories/category.dart';
import '../statistics/statistics_repository.dart';
import 'home_spend_bar.dart';

/// Monthly totals and the spending bar, directly on the page.
class HomeMonth extends StatelessWidget {
  const HomeMonth({
    super.key,
    required this.statistics,
    required this.currency,
    required this.now,
    required this.hidden,
    this.categories = const [],
    this.onOpenStatistics,
  });
  final Statistics statistics;
  final String currency;
  final DateTime now;
  final bool hidden;
  final List<Category> categories;
  final VoidCallback? onOpenStatistics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totals = statistics.totalsFor(currency);
    final rows = statistics.categoriesFor(currency, 'expense');
    final groups = homeExpenseGroups(rows, categories, theme.brightness);
    String money(BigInt amount) =>
        hidden ? maskedAmount : formatAmount(amount, currency);
    final labelStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    Widget metric(String label, BigInt amount, IconData icon, {Color? color}) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 15, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Flexible(child: Text(label, style: labelStyle)),
              ],
            ),
            const SizedBox(height: 7),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                money(amount),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: color,
                  letterSpacing: -.5,
                ),
              ),
            ),
          ],
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Tu mes de un vistazo',
                style: theme.textTheme.titleMedium,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatMonthYear(DateTime(now.year, now.month), now: now),
              style: labelStyle,
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: metric(
                'Ingresos',
                totals?.income ?? BigInt.zero,
                LucideIcons.arrowDownLeft,
                color: PistoColors.of(context).income,
              ),
            ),
            const SizedBox(width: 24),
            Expanded(
              child: metric(
                'Gastos',
                totals?.expense ?? BigInt.zero,
                LucideIcons.arrowUpRight,
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        const Divider(height: 1),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Text(
                'En qué se va tu dinero',
                style: theme.textTheme.labelLarge,
              ),
            ),
            if (onOpenStatistics != null)
              TextButton(
                onPressed: onOpenStatistics,
                child: const Text('Ver análisis'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if ((totals?.expense ?? BigInt.zero) <= BigInt.zero)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Text('Aún no hay gastos este mes.', style: labelStyle),
          )
        else if (groups.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Text(
              'El desglose por categoría no está disponible.',
              style: labelStyle,
            ),
          )
        else
          HomeSpendBar(
            key: ValueKey('${now.year}:${now.month}:$currency'),
            groups: groups,
            currency: currency,
            hidden: hidden,
          ),
      ],
    );
  }
}
