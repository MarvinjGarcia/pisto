import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/semantic_colors.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/money_text.dart';
import '../../core/widgets/pressable.dart';

/// El saldo total, lo primero y lo más grande de Inicio. Va directo sobre el
/// papel, sin tarjeta ni gráfica propia: lo que viene debajo (el mes) ya cuenta
/// cómo va el dinero. Tocarlo abre Cuentas, donde está el desglose.
class HomeBalance extends StatelessWidget {
  const HomeBalance({
    super.key,
    required this.currency,
    required this.currencies,
    required this.onCurrency,
    required this.total,
    required this.hidden,
    this.onOpenAccounts,
  });

  final String currency;

  /// Monedas con saldo; el selector solo aparece si hay más de una (con una sola,
  /// el símbolo del importe ya dice cuál es).
  final List<String> currencies;
  final ValueChanged<String> onCurrency;
  final BigInt total;
  final bool hidden;

  /// Abre Cuentas; sin él, el saldo no es un botón.
  final VoidCallback? onOpenAccounts;

  static const _size = 42.0, _weight = FontWeight.w800;

  /// Hasta dónde llega la cifra, desde la izquierda; oculta, nada estorba.
  double reach(BuildContext context) => hidden
      ? 0
      : MoneyText.widthOf(
          context,
          total,
          currency,
          size: _size,
          weight: _weight,
          spacedSymbol: true,
        );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = PistoColors.of(context);
    final foreground = scheme.onSurface;
    final soft = scheme.onSurfaceVariant;
    final radius = BorderRadius.circular(PistoTokens.radiusMd);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  button: onOpenAccounts != null,
                  hint: onOpenAccounts == null ? null : 'Abre Cuentas',
                  child: Sinks(
                    child: InkWell(
                      onTap: onOpenAccounts,
                      borderRadius: radius,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Con la letra muy grande el rótulo baja de renglón en
                            // lugar de empujar el selector de moneda y el ojo.
                            Flexible(
                              child: Text(
                                'Tienes en total',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: soft,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (currencies.length > 1)
              _CurrencySelector(
                currency: currency,
                currencies: currencies,
                color: foreground,
                onSelected: onCurrency,
              ),
          ],
        ),
        Sinks(
          child: InkWell(
            onTap: onOpenAccounts,
            borderRadius: radius,
            // Al aparecer la cifra cuenta desde cero; si luego cambia (un
            // movimiento nuevo), rueda del saldo anterior al nuevo.
            child: MoneyText(
              total,
              currency,
              key: ValueKey('home-count:$currency'),
              size: _size,
              weight: _weight,
              color: foreground,
              softColor: soft,
              negativeColor: colors.negative,
              hidden: hidden,
              countOnAppear: true,
              semanticsPrefix: 'Saldo total',
              spacedSymbol: true,
            ),
          ),
        ),
      ],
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
            Icon(LucideIcons.chevronDown, size: 18, color: color),
          ],
        ),
      ),
    );
  }
}
