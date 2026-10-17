import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../motion/motion.dart';
import 'chart_format.dart';

/// Tendencia en una línea de 2 px sin ejes. Al tocar, un punto marca el día y el
/// texto de debajo (`captionAt`) da su valor; sin tocar muestra `caption`.
class Sparkline extends StatefulWidget {
  const Sparkline({
    super.key,
    required this.values,
    required this.captionAt,
    required this.caption,
    required this.semanticLabel,
    this.height = 64,
    this.color,
    this.ringColor,
    this.captionColor,
  });
  final List<BigInt> values;
  final String Function(int index) captionAt;
  final String caption;
  final String semanticLabel;
  final double height;

  /// Colores propios para dibujarla sobre una superficie que no es la del tema
  /// (por ejemplo el saldo en tinta): trazo, aro del punto y texto de debajo.
  final Color? color, ringColor, captionColor;
  @override
  State<Sparkline> createState() => _SparklineState();
}

class _SparklineState extends State<Sparkline> {
  int? _selected;

  void _select(int? index) {
    if (index != _selected) setState(() => _selected = index);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final values = widget.values;
    final selected = _selected != null && _selected! < values.length
        ? _selected
        : null;
    final caption = selected == null
        ? widget.caption
        : widget.captionAt(selected);
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: widget.captionColor ?? scheme.onSurfaceVariant);
    if (values.length < 2) {
      return SizedBox(height: widget.height + 22);
    }
    final doubles = values.map(drawValue).toList();
    final lo = doubles.reduce(math.min), hi = doubles.reduce(math.max);
    final pad = hi == lo ? math.max(1.0, hi.abs() * .05) : (hi - lo) * .14;
    final color = widget.color ?? scheme.onSurface;
    final last = values.length - 1;
    final focus = selected ?? last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: widget.height,
          // El dibujo es decorativo para lectores de pantalla: el valor va en el texto.
          child: Semantics(
            label: widget.semanticLabel,
            image: true,
            child: ExcludeSemantics(
              child: LineChart(
                duration: motionDuration(context, const Duration(milliseconds: 200)),
                LineChartData(
                  minX: 0,
                  maxX: last.toDouble(),
                  minY: lo - pad,
                  maxY: hi + pad,
                  gridData: const FlGridData(show: false),
                  titlesData: const FlTitlesData(show: false),
                  borderData: FlBorderData(show: false),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipItems: (spots) => [for (final _ in spots) null],
                    ),
                    getTouchedSpotIndicator: (bar, indexes) => [
                      for (final _ in indexes)
                        TouchedSpotIndicatorData(
                          FlLine(color: color.withValues(alpha: .45), strokeWidth: 1),
                          const FlDotData(show: false),
                        ),
                    ],
                    touchCallback: (event, response) => _select(
                      event.isInterestedForInteractions
                          ? response?.lineBarSpots?.firstOrNull?.spotIndex
                          : null,
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: [
                        for (var i = 0; i < doubles.length; i++)
                          FlSpot(i.toDouble(), doubles[i]),
                      ],
                      color: color,
                      barWidth: 2,
                      isStrokeCapRound: true,
                      isStrokeJoinRound: true,
                      dotData: FlDotData(
                        checkToShowDot: (spot, _) => spot.x == focus,
                        getDotPainter: (spot, percent, bar, index) =>
                            FlDotCirclePainter(
                              radius: 4,
                              color: color,
                              strokeWidth: 2,
                              strokeColor: widget.ringColor ?? scheme.surface,
                            ),
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        color: color.withValues(alpha: .1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Semantics(
          liveRegion: true,
          child: Text(
            caption,
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
