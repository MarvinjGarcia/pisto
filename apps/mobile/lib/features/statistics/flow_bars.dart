import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/charts/chart_format.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';
import 'statistics_period.dart';
import 'statistics_repository.dart';

/// Barras de ingresos (verde) y gastos (tinta) por tramo, en un solo eje.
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
    this.height = 200,
    this.hidden = false,
  });
  final List<SeriesPoint> points;
  final String granularity, semanticLabel;

  /// Tramo elegido; sin elección todas las barras se ven completas.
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
    final maximum = doubles.fold<double>(
      0,
      (best, pair) => math.max(best, math.max(pair.$1, pair.$2)),
    );
    final axis = niceAxis(maximum);
    return SizedBox(
      height: height,
      child: Semantics(
        label: semanticLabel,
        image: true,
        child: ExcludeSemantics(
          child: LayoutBuilder(
            builder: (context, box) {
              final slot = (box.maxWidth - 44) / math.max(1, points.length);
              final rod = ((slot - 4) / 2).clamp(2.0, 16.0);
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
                  maxY: axis.top,
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: axis.interval,
                    getDrawingHorizontalLine: (_) =>
                        FlLine(color: scheme.outlineVariant, strokeWidth: 1),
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
                        barRods: [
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
                                top: Radius.circular(math.min(4, rod / 2)),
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
