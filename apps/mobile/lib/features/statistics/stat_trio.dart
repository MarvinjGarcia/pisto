import 'package:flutter/material.dart';

import '../../core/charts/chart_format.dart';
import '../../core/money_format.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';
import 'statistics_repository.dart';

/// Lo que se está mirando: gastos, ingresos o el neto de ambos.
enum StatMetric { expense, income, net }

/// Ingresos, gastos y neto de un periodo en tres fichas, con la variación
/// frente al periodo anterior bajo cada cifra. Son a la vez el selector de lo
/// que muestran la gráfica y el reparto de debajo: la ficha elegida se rellena
/// de tinta (como los chips elegidos) y se asienta con un pequeño resorte.
class StatTrio extends StatelessWidget {
  const StatTrio({
    super.key,
    required this.income,
    required this.expense,
    required this.net,
    required this.currency,
    required this.selected,
    required this.onSelected,
    this.previous,
    this.comparisons = const {},
    this.hidden = false,
  });
  final BigInt income, expense, net;
  final String currency;
  final StatMetric selected;
  final ValueChanged<StatMetric> onSelected;

  /// Totales del periodo anterior; sin ellos no se muestra variación.
  final CurrencyTotals? previous;

  /// La frase completa de la comparación de cada cifra («↑ 25.0 % más · vs. 12
  /// ago – 10 sept»), que sale en la ayuda de su ficha.
  final Map<StatMetric, String?> comparisons;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    // Sobre la ficha de tinta se usan los colores del tema contrario, que son
    // los que se leen sobre ese fondo.
    final onPaper = PistoColors.of(context);
    final onInk = dark ? PistoColors.light : PistoColors.dark;
    String money(BigInt value, {bool signed = false}) =>
        hidden ? '••••' : formatAmount(value, currency, signed: signed);

    /// «↑ 12.3 %»; verde si el cambio es favorable.
    Widget? change(
      BigInt current,
      BigInt? before, {
      required bool upIsGood,
      required TextStyle? style,
      required PistoColors colors,
    }) {
      if (previous == null || before == null) return null;
      final percent = variationPercent(current, before);
      if (percent == null || percent == 0) return null;
      final good = upIsGood ? percent > 0 : percent < 0;
      return Text(
        '${percent > 0 ? '↑' : '↓'} ${formatVariation(percent)}',
        style: style?.copyWith(
          color: good ? colors.income : null,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    Widget? netChange({
      required TextStyle? style,
      required PistoColors colors,
    }) {
      final before = previous?.net;
      if (before == null) return null;
      final diff = net - before;
      if (diff == BigInt.zero) return null;
      return Text(
        hidden
            ? '${diff > BigInt.zero ? '↑' : '↓'} ••••'
            : '${diff > BigInt.zero ? '↑' : '↓'} ${formatAmount(diff.abs(), currency)}',
        style: style?.copyWith(
          color: diff > BigInt.zero ? colors.income : null,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    Widget tile(StatMetric metric, String label, BigInt value) {
      final chosen = selected == metric;
      final colors = chosen ? onInk : onPaper;
      final ink = chosen ? scheme.surface : scheme.onSurface;
      final small = theme.textTheme.bodySmall?.copyWith(
        color: chosen ? ink.withValues(alpha: .75) : scheme.onSurfaceVariant,
        fontSize: 11.5,
      );
      final amountColor = hidden
          ? ink
          : switch (metric) {
              StatMetric.income => colors.income,
              StatMetric.net when net.isNegative => colors.negative,
              _ => ink,
            };
      final delta = switch (metric) {
        StatMetric.income => change(
          income,
          previous?.income,
          upIsGood: true,
          style: small,
          colors: colors,
        ),
        StatMetric.expense => change(
          expense,
          previous?.expense,
          upIsGood: false,
          style: small,
          colors: colors,
        ),
        StatMetric.net => netChange(style: small, colors: colors),
      };
      final body = MergeSemantics(
        child: Semantics(
          button: true,
          selected: chosen,
          child: AnimatedScale(
            scale: chosen ? 1 : .97,
            duration: motionDuration(context, PistoMotion.springDuration),
            curve: PistoMotion.spring,
            child: AnimatedContainer(
              duration: motionDuration(context, PistoMotion.standard),
              curve: PistoMotion.curve,
              decoration: BoxDecoration(
                color: chosen
                    ? scheme.onSurface
                    : scheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: chosen ? scheme.onSurface : scheme.outlineVariant,
                ),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: () => onSelected(metric),
                  borderRadius: BorderRadius.circular(18),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 11, 10, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: small?.copyWith(
                            fontWeight: chosen ? FontWeight.w700 : null,
                          ),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            money(value),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: amountColor,
                            ),
                          ),
                        ),
                        if (delta != null) ...[
                          const SizedBox(height: 3),
                          delta,
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final message = comparisons[metric];
      return Expanded(
        child: message == null ? body : Tooltip(message: message, child: body),
      );
    }

    return Semantics(
      container: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            tile(StatMetric.income, 'Ingresos', income),
            const SizedBox(width: 8),
            tile(StatMetric.expense, 'Gastos', expense),
            const SizedBox(width: 8),
            tile(StatMetric.net, 'Neto', net),
          ],
        ),
      ),
    );
  }
}
