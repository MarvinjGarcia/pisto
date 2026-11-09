import 'package:flutter/material.dart';

import '../../core/charts/chart_format.dart';
import '../../core/money_format.dart';
import '../../core/theme/semantic_colors.dart';
import 'statistics_repository.dart';

/// Lo que se está mirando: gastos, ingresos o el neto de ambos.
enum StatMetric { expense, income, net }

/// Ingresos, gastos y neto de un periodo en tres columnas separadas por
/// hilos, con la variación frente al periodo anterior bajo cada cifra. Son a la
/// vez el selector de lo que muestran la gráfica y el reparto de debajo: la
/// columna elegida lleva una barra de tinta.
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
  /// ago – 10 sept»), que sale en la ayuda de su pestaña.
  final Map<StatMetric, String?> comparisons;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = PistoColors.of(context);
    final line = BorderSide(color: theme.colorScheme.outlineVariant);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontSize: 11.5,
    );
    String money(BigInt value, {bool signed = false}) =>
        hidden ? '••••' : formatAmount(value, currency, signed: signed);

    /// «↑ 12.3 %»; verde si el cambio es favorable, tinta si no.
    Widget? change(BigInt current, BigInt? before, {required bool upIsGood}) {
      if (previous == null || before == null) return null;
      final percent = variationPercent(current, before);
      if (percent == null || percent == 0) return null;
      final good = upIsGood ? percent > 0 : percent < 0;
      return Text(
        '${percent > 0 ? '↑' : '↓'} ${formatVariation(percent)}',
        style: muted?.copyWith(
          color: good ? colors.income : null,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    Widget netChange() {
      final before = previous?.net;
      if (before == null) return const SizedBox.shrink();
      final diff = net - before;
      if (diff == BigInt.zero) return const SizedBox.shrink();
      return Text(
        hidden
            ? '${diff > BigInt.zero ? '↑' : '↓'} ••••'
            : '${diff > BigInt.zero ? '↑' : '↓'} ${formatAmount(diff.abs(), currency)}',
        style: muted?.copyWith(
          color: diff > BigInt.zero ? colors.income : null,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    Widget cell(
      StatMetric metric,
      String label,
      BigInt value, {
      Color? color,
      Widget? delta,
      bool signed = false,
    }) {
      final chosen = selected == metric;
      final body = MergeSemantics(
        child: Semantics(
          button: true,
          selected: chosen,
          child: InkWell(
            onTap: () => onSelected(metric),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: chosen
                    ? theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: .6,
                      )
                    : null,
                border: Border(
                  bottom: BorderSide(
                    color: chosen
                        ? theme.colorScheme.onSurface
                        : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: muted?.copyWith(
                        fontWeight: chosen ? FontWeight.w700 : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        money(value, signed: signed),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ),
                    if (delta != null) ...[const SizedBox(height: 2), delta],
                  ],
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

    final divider = VerticalDivider(
      width: 1,
      color: theme.colorScheme.outlineVariant,
    );
    return Semantics(
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: line, bottom: line),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              cell(
                StatMetric.income,
                'Ingresos',
                income,
                color: hidden ? null : colors.income,
                delta: change(income, previous?.income, upIsGood: true),
              ),
              divider,
              cell(
                StatMetric.expense,
                'Gastos',
                expense,
                delta: change(expense, previous?.expense, upIsGood: false),
              ),
              divider,
              cell(
                StatMetric.net,
                'Neto',
                net,
                color: hidden || !net.isNegative ? null : colors.negative,
                delta: netChange(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
