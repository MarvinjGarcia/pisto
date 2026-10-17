import 'package:flutter/material.dart';

import '../../core/charts/chart_format.dart';
import '../../core/money_format.dart';
import '../../core/theme/semantic_colors.dart';
import '../statistics/statistics_repository.dart';

/// Resumen mensual: ingresos y gastos como contexto, con el balance del mes
/// como dato principal.
class HomeMonthSummary extends StatelessWidget {
  const HomeMonthSummary({
    super.key,
    required this.totals,
    required this.previous,
    required this.hidden,
    this.previousRange,
  });

  final CurrencyTotals totals;
  final CurrencyTotals? previous;
  final bool hidden;

  /// «14 sep – 30 sep»: el tramo con el que se compara, para que «anterior» no
  /// quede ambiguo.
  final String? previousRange;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    String money(BigInt amount) =>
        hidden ? '••••' : formatAmount(amount, totals.currency);

    Widget secondary(String label, BigInt amount, Color color) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            money(amount),
            maxLines: 1,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );

    final netDifference = previous == null ? null : totals.net - previous!.net;
    final netVariation = previous == null || previous!.net <= BigInt.zero
        ? null
        : variationPercent(totals.net, previous!.net);
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.45;
    final positive = netVariation != null && netVariation > 0;
    final variationColor = positive
        ? PistoColors.of(context).income
        : PistoColors.of(context).negative;

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: secondary(
                  'Ingresos',
                  totals.income,
                  PistoColors.of(context).income,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: secondary(
                  'Gastos',
                  totals.expense,
                  // El rojo es solo para saldos negativos: el gasto va en tinta.
                  PistoColors.of(context).expense,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text('Balance del mes', style: muted),
              if (netVariation != null && netVariation != 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: variationColor.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    hidden
                        ? '••••'
                        : '${positive ? '↑' : '↓'} ${formatVariation(netVariation)}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: hidden
                          ? theme.colorScheme.onSurfaceVariant
                          : variationColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              money(totals.net),
              maxLines: 1,
              style:
                  (largeText
                          ? theme.textTheme.titleLarge
                          : theme.textTheme.headlineSmall)
                      ?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.4,
                        color: !hidden && totals.net.isNegative
                            ? PistoColors.of(context).negative
                            : theme.colorScheme.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
            ),
          ),
          if (netDifference != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                hidden || netDifference == BigInt.zero
                    ? 'Comparado con ${previousRange ?? 'el período anterior'}'
                    : previousRange == null
                    ? '${money(netDifference.abs())} ${netDifference > BigInt.zero ? 'más' : 'menos'} que el período anterior'
                    : '${money(netDifference.abs())} ${netDifference > BigInt.zero ? 'más' : 'menos'} · vs. $previousRange',
                style: muted,
              ),
            ),
        ],
      ),
    );
  }
}
