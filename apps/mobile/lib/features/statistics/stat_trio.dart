import 'package:flutter/material.dart';

import '../../core/money_format.dart';
import '../../core/motion/count_up.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/pressable.dart';

/// Lo que se está mirando: gastos o ingresos. El neto solo se muestra.
enum StatMetric { expense, income, net }

/// «Entró / Salió / Quedó»: lo que entró, lo que salió y lo que quedó en el
/// periodo, en tres columnas sin caja propia (van dentro de la tarjeta del
/// resumen). Entró y Salió eligen además qué cuentan las barras, la gráfica y el
/// desglose; la elegida va subrayada en tinta, como una pestaña.
class StatTrio extends StatelessWidget {
  const StatTrio({
    super.key,
    required this.income,
    required this.expense,
    required this.net,
    required this.currency,
    required this.selected,
    required this.onSelected,
    this.comparisons = const {},
    this.hidden = false,
  });
  final BigInt income, expense, net;
  final String currency;

  /// [StatMetric.expense] o [StatMetric.income].
  final StatMetric selected;
  final ValueChanged<StatMetric> onSelected;

  /// La comparación con el periodo anterior de las cifras que no están elegidas
  /// («L 500.00 más que en noviembre»), que sale en la ayuda de su columna. La de
  /// la elegida se ve debajo.
  final Map<StatMetric, String?> comparisons;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = PistoColors.of(context);
    final base = theme.textTheme.bodyMedium;

    Widget column(StatMetric metric, String label, BigInt value) {
      final selectable = metric != StatMetric.net;
      final chosen = selectable && selected == metric;
      final amountColor = hidden
          ? scheme.onSurface
          : switch (metric) {
              StatMetric.income => colors.income,
              StatMetric.net when value.isNegative => colors.negative,
              _ => scheme.onSurface,
            };
      final content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: base?.copyWith(
              fontSize: 12.5,
              fontWeight: chosen ? FontWeight.w700 : FontWeight.w600,
              color: chosen ? scheme.onSurface : scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: _Figure(
              value: value,
              currency: currency,
              hidden: hidden,
              style: base?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: amountColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      );
      Widget body = selectable
          ? MergeSemantics(
              child: Semantics(
                button: true,
                selected: chosen,
                child: Sinks(
                  scale: .97,
                  child: InkWell(
                    onTap: () => onSelected(metric),
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: content,
                    ),
                  ),
                ),
              ),
            )
          : MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: content,
              ),
            );
      final message = comparisons[metric];
      if (message != null) body = Tooltip(message: message, child: body);
      return Expanded(
        child: Container(
          padding: EdgeInsets.only(
            bottom: 6,
            right: metric == StatMetric.net ? 0 : 8,
          ),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: chosen ? scheme.onSurface : colors.surfaceMuted,
                width: 2,
              ),
            ),
          ),
          child: body,
        ),
      );
    }

    return Semantics(
      container: true,
      // Con letra grande un importe se encoge más que otro: el subrayado queda a la
      // misma altura en los tres.
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            column(StatMetric.income, 'Entró', income),
            column(StatMetric.expense, 'Salió', expense),
            column(StatMetric.net, 'Quedó', net),
          ],
        ),
      ),
    );
  }
}

/// La cifra de una columna, que «cuenta»: desde cero la primera vez que se ve y,
/// cuando cambia (otro periodo, otra cuenta), desde lo que se veía hasta lo
/// nuevo. Con otra moneda salta: no es el mismo número que cambió.
///
/// Es lo mismo que hace `MoneyText`, pero con la letra del trío (símbolo y
/// centavos del mismo tamaño que la cifra: a 16 no caben a la mitad). La cuenta
/// es la de [CountUp.fraction]: aritmética exacta con `BigInt`, y el último
/// cuadro es exactamente [value]. Los lectores de pantalla solo oyen el valor
/// final. Oculta, o con «reducir animaciones», no cuenta.
class _Figure extends StatefulWidget {
  const _Figure({
    required this.value,
    required this.currency,
    required this.hidden,
    required this.style,
  });
  final BigInt value;
  final String currency;
  final bool hidden;
  final TextStyle? style;

  @override
  State<_Figure> createState() => _FigureState();
}

class _FigureState extends State<_Figure> {
  /// De dónde sale la cuenta (de cero la primera vez; oculta, de ninguna parte)
  /// y lo que se ve en este cuadro.
  late BigInt _from = widget.hidden ? widget.value : BigInt.zero;
  late BigInt _shown = _from;
  int _serial = 0;

  @override
  void didUpdateWidget(_Figure old) {
    super.didUpdateWidget(old);
    if (old.currency != widget.currency || widget.hidden) {
      // Otra moneda no es «el mismo número que cambió», y lo oculto no se ve
      // cambiar: salta.
      _from = _shown = widget.value;
      _serial++;
    } else if (old.value != widget.value) {
      // Si cambia a media cuenta, sigue desde donde iba.
      _from = _shown;
      _serial++;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.hidden) return Text('••••', style: widget.style);
    final target = widget.value;
    Widget figure(BigInt shown) {
      _shown = shown;
      return Text(formatAmount(shown, widget.currency), style: widget.style);
    }

    return Semantics(
      label: formatAmount(target, widget.currency),
      excludeSemantics: true,
      child: _from == target || reduceMotion(context)
          ? figure(target)
          : TweenAnimationBuilder<double>(
              key: ValueKey(_serial),
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              // Ya llegó: lo que venga después parte de aquí.
              onEnd: () => _from = widget.value,
              builder: (context, t, _) =>
                  figure(_from + CountUp.fraction(target - _from, t)),
            ),
    );
  }
}
