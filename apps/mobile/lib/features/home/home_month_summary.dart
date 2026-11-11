import 'package:flutter/material.dart';

import '../../core/charts/chart_format.dart';
import '../../core/money_format.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/theme/tokens.g.dart';
import '../statistics/statistics_repository.dart';

/// Resumen mensual, sin caja: primero el neto del mes (lo que quedó, con su
/// variación) y, debajo de una línea fina, lo que lo compone: ingresos y gastos.
/// El neto es la respuesta y lo demás su desglose, así que no compiten en
/// tamaño. Va directo sobre el papel en lugar de dentro de otra tarjeta.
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
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            money(amount),
            maxLines: 1,
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -.2,
            ),
          ),
        ),
      ],
    );

    final netDifference = previous == null ? null : totals.net - previous!.net;
    final netVariation = previous == null || previous!.net <= BigInt.zero
        ? null
        : variationPercent(totals.net, previous!.net);
    final positive = netVariation != null && netVariation > 0;
    final variationColor = positive
        ? PistoColors.of(context).income
        : PistoColors.of(context).negative;
    final showChip = netVariation != null && netVariation != 0;
    // Con qué se compara y por cuánto, en una frase: «↑ L 17,162.00 más que el
    // período anterior (22 oct – 31 oct)». Con píldora vive en su ayuda
    // (pulsación prolongada y lector de pantalla); sin ella se escribe bajo el
    // neto.
    final comparison = netDifference == null
        ? null
        : hidden || netDifference == BigInt.zero
        ? 'Comparado con ${previousRange ?? 'el período anterior'}'
        : '${netDifference > BigInt.zero ? '↑' : '↓'} ${money(netDifference.abs())} ${netDifference > BigInt.zero ? 'más' : 'menos'} que el período anterior${previousRange == null ? '' : ' ($previousRange)'}';

    Widget chip() {
      final pill = Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: variationColor.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(PistoTokens.radiusPill),
        ),
        child: Text(
          hidden
              ? '••••'
              : '${positive ? '↑' : '↓'} ${formatVariation(netVariation!)}',
          style: theme.textTheme.labelMedium?.copyWith(
            color: hidden ? theme.colorScheme.onSurfaceVariant : variationColor,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      return comparison == null
          ? pill
          : Tooltip(message: comparison, child: pill);
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Neto', style: muted),
          const SizedBox(height: 4),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Text(
                money(totals.net),
                maxLines: 1,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.4,
                  color: !hidden && totals.net.isNegative
                      ? PistoColors.of(context).negative
                      : theme.colorScheme.onSurface,
                ),
              ),
              if (showChip) chip(),
            ],
          ),
          if (!showChip && comparison != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(comparison, style: muted),
            ),
          const SizedBox(height: 16),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          const SizedBox(height: 16),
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
        ],
      ),
    );
  }
}
