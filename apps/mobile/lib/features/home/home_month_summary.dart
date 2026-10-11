import 'package:flutter/material.dart';

import '../../core/charts/chart_format.dart';
import '../../core/money_format.dart';
import '../../core/theme/semantic_colors.dart';
import '../statistics/statistics_repository.dart';

/// Two primary amounts, with the net and comparison on a quieter second level.
class HomeMonthSummary extends StatelessWidget {
  const HomeMonthSummary({
    super.key,
    required this.totals,
    required this.previous,
    required this.hidden,
  });
  final CurrencyTotals totals;
  final CurrencyTotals? previous;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    String money(BigInt amount) =>
        hidden ? '••••' : formatAmount(amount, totals.currency);
    Widget cell(String label, BigInt amount, BigInt? before, {Color? color}) {
      final delta = before == null ? null : variationPercent(amount, before);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            money(amount),
            style: theme.textTheme.titleLarge?.copyWith(
              color: hidden ? null : color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (delta != null && delta != 0) ...[
            const SizedBox(height: 4),
            Text(
              hidden
                  ? '••••'
                  : '${delta > 0 ? '↑' : '↓'} ${formatVariation(delta)}',
              style: muted,
            ),
          ],
        ],
      );
    }

    final netDifference = previous == null ? null : totals.net - previous!.net;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final income = cell(
              'Ingresos',
              totals.income,
              previous?.income,
              color: PistoColors.of(context).income,
            );
            final expense = cell('Gastos', totals.expense, previous?.expense);
            if (MediaQuery.textScalerOf(context).scale(1) > 1.5) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [income, const SizedBox(height: 20), expense],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: income),
                const SizedBox(width: 24),
                Expanded(child: expense),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        const Divider(),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 16,
          runSpacing: 4,
          children: [
            Text('Neto del mes', style: theme.textTheme.bodyMedium),
            Text(
              money(totals.net),
              style: theme.textTheme.titleSmall?.copyWith(
                color: !hidden && totals.net.isNegative
                    ? PistoColors.of(context).negative
                    : null,
              ),
            ),
          ],
        ),
        if (previous != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              hidden || netDifference == BigInt.zero
                  ? 'Comparado con el período anterior'
                  : 'Neto ${netDifference! > BigInt.zero ? '↑' : '↓'} ${money(netDifference.abs())} frente al período anterior',
              style: muted,
            ),
          ),
      ],
    );
  }
}
