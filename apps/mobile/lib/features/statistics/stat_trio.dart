import 'package:flutter/material.dart';

import '../../core/charts/chart_format.dart';
import '../../core/money_format.dart';
import '../../core/theme/semantic_colors.dart';
import 'statistics_repository.dart';

/// Ingresos, gastos y neto de un periodo en tres columnas separadas por
/// hilos, con la variación frente al periodo anterior bajo cada cifra.
class StatTrio extends StatelessWidget {
  const StatTrio({
    super.key,
    required this.income,
    required this.expense,
    required this.net,
    required this.currency,
    this.previous,
    this.hidden = false,
  });
  final BigInt income, expense, net;
  final String currency;

  /// Totales del periodo anterior; sin ellos no se muestra variación.
  final CurrencyTotals? previous;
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
      String label,
      BigInt value, {
      Color? color,
      Widget? delta,
      bool signed = false,
    }) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: muted),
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
    );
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
                'Ingresos',
                income,
                color: hidden ? null : colors.income,
                delta: change(income, previous?.income, upIsGood: true),
              ),
              divider,
              cell(
                'Gastos',
                expense,
                delta: change(expense, previous?.expense, upIsGood: false),
              ),
              divider,
              cell(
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
