import 'package:flutter/material.dart';

import '../../core/charts/sparkline.dart';
import '../../core/format.dart';
import '../../core/money_format.dart';
import '../../core/motion/count_up.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/theme/tokens.g.dart';
import '../statistics/statistics_period.dart';
import '../statistics/statistics_repository.dart';

/// El saldo total, lo primero que se ve en Inicio. Va sobre el papel más
/// hondo del tema (el mismo de las pistas de las barras), un escalón por debajo
/// de las tarjetas claras de abajo: se distingue sin oscurecer la pantalla ni
/// recurrir a degradados o al amarillo (reservado a la acción).
class HomeBalanceCard extends StatelessWidget {
  const HomeBalanceCard({
    super.key,
    required this.currency,
    required this.currencies,
    required this.onCurrency,
    required this.total,
    required this.balance,
    required this.hidden,
    required this.money,
    this.onToggleHidden,
  });

  final String currency;

  /// El ojo de la esquina oculta o muestra los saldos; sin él (privacidad
  /// desactivada) no se dibuja.
  final VoidCallback? onToggleHidden;

  /// Monedas con saldo; el selector solo aparece si hay más de una.
  final List<String> currencies;
  final ValueChanged<String> onCurrency;
  final BigInt total;

  /// Evolución de los últimos 30 días; sin ella solo se ve el saldo.
  final CurrencyBalance? balance;
  final bool hidden;

  /// Importe con la privacidad aplicada («••••» si los totales están ocultos).
  final String Function(BigInt value, String currency) money;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = PistoColors.of(context);
    final background = colors.surfaceMuted;
    final foreground = scheme.onSurface;
    final soft = foreground.withValues(alpha: .68);
    final points = balance?.points ?? const <BalancePoint>[];
    final change = balance == null ? null : balance!.last - balance!.start;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(PistoTokens.radiusXl + 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Saldo total',
                  style: theme.textTheme.bodySmall?.copyWith(color: soft),
                ),
              ),
              _CurrencySelector(
                currency: currency,
                currencies: currencies,
                color: foreground,
                onSelected: onCurrency,
              ),
              if (onToggleHidden != null)
                IconButton(
                  tooltip: hidden ? 'Mostrar saldos' : 'Ocultar saldos',
                  onPressed: onToggleHidden,
                  iconSize: 20,
                  visualDensity: VisualDensity.compact,
                  style: IconButton.styleFrom(foregroundColor: foreground),
                  icon: Icon(
                    hidden
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                ),
            ],
          ),
          CountUp(
            key: ValueKey('home-count:$currency'),
            value: total,
            enabled: !hidden,
            builder: (context, shown) => _HeroAmount(
              minor: total,
              shown: shown,
              currency: currency,
              hidden: hidden,
              color: foreground,
              soft: soft,
              negativeTone: colors.negative,
            ),
          ),
          if (change != null) ...[
            const SizedBox(height: 10),
            _Change(
              change: change,
              currency: currency,
              hidden: hidden,
              money: money,
              foreground: foreground,
              soft: soft,
              up: colors.income,
            ),
          ],
          if (balance != null && points.length > 1) ...[
            const SizedBox(height: 12),
            Sparkline(
              height: 44,
              color: foreground,
              ringColor: background,
              captionColor: soft,
              values: [for (final point in points) point.balance],
              caption: formatRange(points.first.period, points.last.period),
              captionAt: (i) =>
                  '${formatWeekday(points[i].period)} · ${money(points[i].balance, currency)}',
              semanticLabel:
                  'Tendencia del saldo en 30 días: de ${money(balance!.start, currency)} a ${money(balance!.last, currency)}',
            ),
          ],
        ],
      ),
    );
  }
}

class _CurrencySelector extends StatelessWidget {
  const _CurrencySelector({
    required this.currency,
    required this.currencies,
    required this.color,
    required this.onSelected,
  });
  final String currency;
  final List<String> currencies;
  final Color color;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: color);
    if (currencies.length < 2) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(currency, style: label),
      );
    }
    return PopupMenuButton<String>(
      tooltip: 'Cambiar moneda',
      initialValue: currency,
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final code in currencies)
          PopupMenuItem(value: code, child: Text(code)),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(currency, style: label),
            const SizedBox(width: 4),
            Icon(Icons.expand_more, size: 18, color: color),
          ],
        ),
      ),
    );
  }
}

/// «↑ L 14,092.00» en una píldora y «en 30 días» al lado. Verde si el saldo
/// sube; si baja va en el color del texto, porque el rojo se reserva a los
/// saldos negativos.
class _Change extends StatelessWidget {
  const _Change({
    required this.change,
    required this.currency,
    required this.hidden,
    required this.money,
    required this.foreground,
    required this.soft,
    required this.up,
  });
  final BigInt change;
  final String currency;
  final bool hidden;
  final String Function(BigInt value, String currency) money;
  final Color foreground, soft, up;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (change == BigInt.zero) {
      return Text(
        'Sin cambios en 30 días',
        style: theme.textTheme.bodySmall?.copyWith(color: soft),
      );
    }
    final rises = change > BigInt.zero;
    final color = rises ? up : foreground;
    final amount = money(change.abs(), currency);
    return Semantics(
      label: hidden
          ? 'Cambio del saldo en 30 días oculto'
          : 'El saldo ${rises ? 'subió' : 'bajó'} $amount en 30 días',
      excludeSemantics: true,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              // Papel claro sobre el fondo de la tarjeta: el verde se lee mejor
              // que sobre un tinte de sí mismo.
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(PistoTokens.radiusPill),
            ),
            child: Text(
              '${rises ? '↑' : '↓'} $amount',
              style: theme.textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Text(
            'en 30 días',
            style: theme.textTheme.bodySmall?.copyWith(color: soft),
          ),
        ],
      ),
    );
  }
}

/// El saldo grande: símbolo y decimales en tono suave, cifra en negrita.
class _HeroAmount extends StatelessWidget {
  const _HeroAmount({
    required this.minor,
    required this.shown,
    required this.currency,
    required this.hidden,
    required this.color,
    required this.soft,
    required this.negativeTone,
  });

  /// Saldo real (lo que oye el lector de pantalla) y el que se dibuja ahora
  /// (parcial mientras la cifra «cuenta»).
  final BigInt minor, shown;
  final String currency;
  final bool hidden;
  final Color color, soft, negativeTone;

  @override
  Widget build(BuildContext context) {
    final symbol = currencySymbol(currency);
    final text = formatAmount(shown.abs(), currency);
    final dot = text.lastIndexOf('.');
    final units = text.substring(0, dot).substring(symbol.length).trim();
    final cents = text.substring(dot);
    final negative = minor.isNegative && !hidden;
    final negativeColor = negativeTone;
    return Semantics(
      label: hidden
          ? 'Saldo total oculto'
          : 'Saldo total ${formatAmount(minor, currency)}',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: negative ? '−$symbol ' : '$symbol ',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: negative ? negativeColor : soft,
                ),
              ),
              TextSpan(
                text: hidden ? '••••••' : units,
                style: TextStyle(
                  fontSize: 46,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1,
                  color: negative ? negativeColor : color,
                ),
              ),
              if (!hidden)
                TextSpan(
                  text: cents,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    color: soft,
                  ),
                ),
            ],
          ),
          maxLines: 1,
        ),
      ),
    );
  }
}
