import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/money_format.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';
import 'statistics_repository.dart';

/// Lo de un mes en la gráfica de «Gastos por mes».
typedef MonthAmount = ({DateTime month, BigInt amount});

/// Junta en meses los tramos de una serie (puede traer varios tramos por mes, o
/// ninguno): devuelve los [count] meses que terminan en el de [end], los vacíos
/// en cero.
List<MonthAmount> monthsEndingAt(
  DateTime end,
  List<SeriesPoint> points, {
  required BigInt Function(SeriesPoint point) value,
  int count = 6,
}) => [
  for (var i = count - 1; i >= 0; i--)
    () {
      final month = DateTime(end.year, end.month - i);
      final amount = points
          .where(
            (p) => p.period.year == month.year && p.period.month == month.month,
          )
          .fold(BigInt.zero, (sum, p) => sum + value(p));
      return (month: month, amount: amount);
    }(),
];

/// «12.5 mil»: la cifra corta sobre la barra elegida (con un decimal hasta los
/// cien mil, para que meses parecidos no se lean iguales).
String shortAmount(BigInt minor) {
  final units = minor.abs() ~/ BigInt.from(100);
  final sign = minor.isNegative ? '−' : '';
  String tenths(BigInt value, int unit) {
    final scaled =
        (value * BigInt.from(10) + BigInt.from(unit ~/ 2)) ~/ BigInt.from(unit);
    final whole = scaled ~/ BigInt.from(10), decimal = scaled % BigInt.from(10);
    return decimal == BigInt.zero ? '$whole' : '$whole.$decimal';
  }

  // 999,600 se redondea a «1 M», no a «1000 mil».
  if (units >= BigInt.from(999500)) {
    return '$sign${tenths(units, 1000000)} M';
  }
  if (units >= BigInt.from(100000)) {
    final thousands = (units + BigInt.from(500)) ~/ BigInt.from(1000);
    return '$sign$thousands mil';
  }
  if (units >= BigInt.from(1000)) return '$sign${tenths(units, 1000)} mil';
  return '$sign$units';
}

/// Barras redondeadas de los últimos meses: los anteriores en beige y el
/// elegido (al abrir, el último) en tinta con su cifra encima. Tocar otro mes
/// lo elige. Cada barra se lee con su mes y su importe exacto.
class MonthlyBars extends StatefulWidget {
  const MonthlyBars({
    super.key,
    required this.months,
    required this.currency,
    this.hidden = false,
  });
  final List<MonthAmount> months;
  final String currency;
  final bool hidden;

  @override
  State<MonthlyBars> createState() => _MonthlyBarsState();
}

class _MonthlyBarsState extends State<MonthlyBars>
    with SingleTickerProviderStateMixin {
  int? _selected;

  /// Las barras crecen desde abajo, una tras otra, al aparecer y al cambiar de
  /// meses.
  late final _grow = AnimationController(vsync: this, value: 1);
  bool _started = false;

  void _restart() {
    if (reduceMotion(context)) {
      _grow.value = 1;
      return;
    }
    _grow
      ..duration = motionDuration(
        context,
        Duration(milliseconds: 520 + 70 * widget.months.length),
      )
      ..forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _restart();
    }
  }

  @override
  void dispose() {
    _grow.dispose();
    super.dispose();
  }

  /// Cuánto de su alto lleva la barra [index] (0 a 1).
  double _growth(int index, int count) {
    final span = 520 + 70 * count;
    final start = 70 * index / span;
    final end = (start + 520 / span).clamp(0.0, 1.0);
    return Interval(
      start,
      end,
      curve: Curves.easeOutCubic,
    ).transform(_grow.value);
  }

  /// Alto de la barra más alta.
  static const _tallest = 98.0;

  @override
  void didUpdateWidget(MonthlyBars old) {
    super.didUpdateWidget(old);
    if (old.months.length != widget.months.length ||
        old.months.lastOrNull?.month != widget.months.lastOrNull?.month) {
      _selected = null;
      _restart();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = PistoColors.of(context);
    final months = widget.months;
    if (months.isEmpty) return const SizedBox.shrink();
    final selected = _selected != null && _selected! < months.length
        ? _selected!
        : months.length - 1;
    final top = months.fold(
      BigInt.zero,
      (max, m) => m.amount > max ? m.amount : max,
    );
    final base = theme.textTheme.bodySmall;
    // Lo que ocupa la cifra corta sobre la barra, con la letra que se use.
    final labelSpace = MediaQuery.textScalerOf(context).scale(11) * 1.5 + 6;
    return AnimatedBuilder(
      animation: _grow,
      builder: (context, _) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (index, entry) in months.indexed) ...[
            if (index > 0) const SizedBox(width: 10),
            Expanded(
              child: Semantics(
                button: true,
                selected: index == selected,
                label:
                    '${formatMonthYear(entry.month)}: ${widget.hidden ? 'oculto' : formatAmount(entry.amount, widget.currency)}',
                excludeSemantics: true,
                onTap: () => setState(() => _selected = index),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _selected = index),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // El alto de la barra más alta más el de su cifra: elegir
                      // otro mes no mueve nada; la cifra va justo sobre su barra.
                      SizedBox(
                        height: _tallest + labelSpace,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (index == selected) ...[
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    widget.hidden
                                        ? '••••'
                                        : shortAmount(entry.amount),
                                    maxLines: 1,
                                    style: base?.copyWith(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: scheme.onSurface,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                              ],
                              Container(
                                width: double.infinity,
                                // Un mes sin gastos deja un asomo de barra: el mes
                                // está, solo que en cero.
                                height:
                                    (_tallest *
                                            chartRatio(
                                              entry.amount.toString(),
                                              top,
                                            ))
                                        .clamp(6.0, _tallest) *
                                    _growth(index, months.length),
                                decoration: BoxDecoration(
                                  color: index == selected
                                      ? scheme.onSurface
                                      : colors.line,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        formatMonthShort(entry.month),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: base?.copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: index == selected
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
