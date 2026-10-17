import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/charts/chart_format.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';
import 'statistics_period.dart';
import 'statistics_repository.dart';

/// Qué dibujan las barras: solo gastos, solo ingresos o las dos a la vez.
enum FlowSeries { expense, income, both }

/// Barras por tramo en un solo eje. Con una sola serie (gastos o ingresos) la
/// barra más alta, o la que se toca, va a color completo y el resto se atenúa; con
/// [average] se dibuja una línea discontinua del promedio. Con las dos series
/// van pareadas, ingresos en verde y gastos en tinta.
///
/// Tocar un tramo lo selecciona; el detalle exacto lo muestra el texto de
/// lectura que pone la pantalla, igual que la tabla equivalente.
class FlowBars extends StatelessWidget {
  const FlowBars({
    super.key,
    required this.points,
    required this.granularity,
    required this.selected,
    required this.onSelected,
    required this.semanticLabel,
    this.series = FlowSeries.both,
    this.average,
    this.height = 200,
    this.hidden = false,
  });
  final List<SeriesPoint> points;
  final String granularity, semanticLabel;
  final FlowSeries series;

  /// Promedio por tramo, en unidades mayores (solo para dibujar la línea).
  final double? average;

  /// Tramo elegido; sin elección, con una serie se destaca el más alto y con
  /// dos todas las barras se ven completas.
  final int? selected;
  final ValueChanged<int> onSelected;
  final double height;

  /// Oculta las cifras del eje (la forma de las barras se queda).
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final income = PistoColors.of(context).income;
    final expense = scheme.onSurface;
    final style = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: scheme.onSurfaceVariant);
    final doubles = [
      for (final point in points)
        (drawValue(point.income), drawValue(point.expense)),
    ];
    double single((double, double) pair) =>
        series == FlowSeries.income ? pair.$1 : pair.$2;
    final maximum = doubles.fold<double>(
      0,
      (best, pair) => math.max(
        best,
        series == FlowSeries.both
            ? math.max(pair.$1, pair.$2)
            : single(pair),
      ),
    );
    final axis = niceAxis(maximum);
    // La barra destacada de una sola serie: la elegida o, si no, la más alta.
    int? focus = selected;
    if (series != FlowSeries.both && focus == null && maximum > 0) {
      focus = doubles.indexWhere((pair) => single(pair) == maximum);
    }
    final single_ = series != FlowSeries.both;
    final seriesColor = series == FlowSeries.income ? income : expense;
    return SizedBox(
      height: height,
      child: Semantics(
        label: semanticLabel,
        image: true,
        child: ExcludeSemantics(
          child: LayoutBuilder(
            builder: (context, box) {
              final slot = (box.maxWidth - 44) / math.max(1, points.length);
              final rod = single_
                  ? (slot * .62).clamp(2.0, 22.0)
                  : ((slot - 4) / 2).clamp(2.0, 16.0);
              // Un rótulo cada `skip` tramos para que nunca se solapen.
              final skip = math.max(1, (46 / slot).ceil());
              return BarChart(
                duration: motionDuration(
                  context,
                  const Duration(milliseconds: 220),
                ),
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  minY: 0,
                  maxY: math.max(axis.top, (average ?? 0) * 1.05),
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: axis.interval,
                    getDrawingHorizontalLine: (_) =>
                        FlLine(color: scheme.outlineVariant, strokeWidth: 1),
                  ),
                  extraLinesData: average == null || average! <= 0
                      ? null
                      : ExtraLinesData(
                          horizontalLines: [
                            HorizontalLine(
                              y: average!,
                              color: scheme.onSurfaceVariant,
                              strokeWidth: 1.2,
                              dashArray: [5, 4],
                            ),
                          ],
                        ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 44,
                        interval: axis.interval,
                        getTitlesWidget: (value, meta) =>
                            value >= meta.max || hidden
                            ? const SizedBox.shrink()
                            : SideTitleWidget(
                                meta: meta,
                                space: 6,
                                child: Text(compactAmount(value), style: style),
                              ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 24,
                        interval: 1,
                        getTitlesWidget: (value, meta) {
                          final index = value.round();
                          if (index < 0 ||
                              index >= points.length ||
                              (points.length - 1 - index) % skip != 0) {
                            return const SizedBox.shrink();
                          }
                          return SideTitleWidget(
                            meta: meta,
                            space: 6,
                            child: Text(
                              axisLabel(points[index].period, granularity),
                              style: style,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    handleBuiltInTouches: false,
                    touchExtraThreshold: EdgeInsets.fromLTRB(
                      slot / 2,
                      height,
                      slot / 2,
                      0,
                    ),
                    touchCallback: (event, response) {
                      final index = response?.spot?.touchedBarGroupIndex;
                      if (event.isInterestedForInteractions && index != null) {
                        onSelected(index);
                      }
                    },
                  ),
                  barGroups: [
                    for (var i = 0; i < doubles.length; i++)
                      BarChartGroupData(
                        x: i,
                        barsSpace: 1.5,
                        barRods: single_
                            ? [
                                BarChartRodData(
                                  toY: single(doubles[i]),
                                  width: rod,
                                  color: i == focus
                                      ? seriesColor
                                      : seriesColor.withValues(alpha: .38),
                                  borderRadius: BorderRadius.vertical(
                                    top: Radius.circular(math.min(4, rod / 2)),
                                  ),
                                ),
                              ]
                            : [
                                for (final (value, color) in [
                                  (doubles[i].$1, income),
                                  (doubles[i].$2, expense),
                                ])
                                  BarChartRodData(
                                    toY: value,
                                    width: rod,
                                    color: selected == null || i == selected
                                        ? color
                                        : color.withValues(alpha: .5),
                                    borderRadius: BorderRadius.vertical(
                                      top: Radius.circular(
                                        math.min(4, rod / 2),
                                      ),
                                    ),
                                  ),
                              ],
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
