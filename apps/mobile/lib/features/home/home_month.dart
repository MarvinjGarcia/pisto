import 'package:flutter/material.dart';

import '../../core/charts/pace_chart.dart';
import '../../core/format.dart';
import '../../core/money_format.dart';
import '../../core/privacy.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/theme/tokens.g.dart';
import 'month_pace.dart';

/// Cómo va el mes, sin cajas: el neto (lo que queda tras gastar), lo que lo
/// compone y una sola gráfica, el ritmo del gasto contra el mes pasado, con la
/// frase que la resume. Tocar la gráfica abre Estadísticas.
class HomeMonth extends StatelessWidget {
  const HomeMonth({
    super.key,
    required this.pace,
    required this.now,
    required this.hidden,
    this.onOpenStatistics,
  });

  final MonthPace pace;
  final DateTime now;

  /// Importes ocultos («••••»): la forma de la gráfica se conserva.
  final bool hidden;
  final VoidCallback? onOpenStatistics;

  String _money(BigInt amount, {bool signed = false}) =>
      hidden ? maskedAmount : formatAmount(amount, pace.currency, signed: signed);

  static String _capital(String text) =>
      text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = PistoColors.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final month = formatMonthYear(pace.monthStart, now: now);
    final previousMonth = formatMonthYear(pace.previousStart, now: now);
    final negative = !hidden && pace.net.isNegative;

    Widget part(String label, BigInt amount, Color dot) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '$label ', style: muted),
                TextSpan(
                  text: _money(amount),
                  style: muted?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('Balance de $month', style: muted),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            _money(pace.net, signed: true),
            maxLines: 1,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -.5,
              color: negative ? colors.negative : theme.colorScheme.onSurface,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            part('Ingresos', pace.income, colors.income),
            // El rojo es solo para saldos negativos: el gasto va en tinta.
            part('Gastos', pace.expense, colors.expense),
          ],
        ),
        const SizedBox(height: 18),
        if (!pace.hasSpending)
          Text('Aún no hay gastos este mes.', style: muted)
        else ...[
          _Pace(
            pace: pace,
            month: month,
            previousMonth: previousMonth,
            hidden: hidden,
            money: _money,
            onTap: onOpenStatistics,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              _Key(label: _capital(month), color: theme.colorScheme.onSurface),
              if (pace.previous != null)
                _Key(
                  label: _capital(previousMonth),
                  color: colors.lineStrong,
                  dashed: true,
                ),
            ],
          ),
          if (pace.difference != null) ...[
            const SizedBox(height: 6),
            Text(
              _comparison(pace.difference!, previousMonth),
              style: theme.textTheme.labelLarge,
            ),
          ],
        ],
      ],
    );
  }

  /// «↓ L 2,140.00 menos que septiembre a esta altura».
  String _comparison(BigInt difference, String previousMonth) {
    if (hidden) return 'Comparado con $previousMonth a esta altura';
    if (difference == BigInt.zero) {
      return 'Igual que $previousMonth a esta altura';
    }
    final more = difference > BigInt.zero;
    return '${more ? '↑' : '↓'} ${_money(difference.abs())} ${more ? 'más' : 'menos'} que $previousMonth a esta altura';
  }
}

class _Pace extends StatelessWidget {
  const _Pace({
    required this.pace,
    required this.month,
    required this.previousMonth,
    required this.hidden,
    required this.money,
    required this.onTap,
  });

  final MonthPace pace;
  final String month, previousMonth;
  final bool hidden;
  final String Function(BigInt amount, {bool signed}) money;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final today = pace.current.length;
    final label = hidden
        ? 'Gasto acumulado de $month, importes ocultos'
        : 'Gasto acumulado de $month: ${money(pace.spent, signed: false)} hasta el día $today.'
              '${pace.previousToDate == null ? '' : ' En $previousMonth, a esta altura: ${money(pace.previousToDate!, signed: false)}.'}';
    return Semantics(
      button: onTap != null,
      hint: onTap == null ? null : 'Abre Estadísticas',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(PistoTokens.radiusMd),
        child: Column(
          children: [
            PaceChart(
              current: pace.current,
              previous: pace.previous,
              days: pace.days,
              semanticLabel: label,
            ),
            const SizedBox(height: 4),
            ExcludeSemantics(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('1', style: muted),
                  Text('${pace.days}', style: muted),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// La muestra de línea de la leyenda: continua o discontinua, con el mes al lado.
class _Key extends StatelessWidget {
  const _Key({required this.label, required this.color, this.dashed = false});
  final String label;
  final Color color;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: dashed
              ? Row(
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const SizedBox(width: 2),
                      Container(width: 3.5, height: 2, color: color),
                    ],
                  ],
                )
              : Container(width: 14, height: 2.4, color: color),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
