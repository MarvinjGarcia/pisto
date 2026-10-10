import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../motion/motion.dart';
import 'chart_format.dart';

/// Una barra fina por día; la última (hoy) lleva el color de acción y el resto
/// un gris recesivo: el énfasis es una sola barra. Al tocar, `captionAt` da el
/// valor del día; sin tocar se muestra `caption`.
class DailyBars extends StatefulWidget {
  const DailyBars({
    super.key,
    required this.values,
    required this.captionAt,
    required this.caption,
    required this.semanticLabel,
    this.height = 56,
  });
  final List<BigInt> values;
  final String Function(int index) captionAt;
  final String caption;
  final String semanticLabel;
  final double height;
  @override
  State<DailyBars> createState() => _DailyBarsState();
}

class _DailyBarsState extends State<DailyBars> {
  int? _selected;

  void _select(int? index) {
    if (index != _selected) setState(() => _selected = index);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final values = widget.values;
    final focus = _selected != null && _selected! < values.length
        ? _selected!
        : values.length - 1;
    final caption = _selected == null || _selected! >= values.length
        ? widget.caption
        : widget.captionAt(_selected!);
    final doubles = values.map(drawValue).toList();
    final maximum = doubles.isEmpty ? 0.0 : doubles.reduce(math.max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: widget.height,
          child: Semantics(
            label: widget.semanticLabel,
            image: true,
            child: ExcludeSemantics(
              child: LayoutBuilder(
                builder: (context, box) {
                  final slot = box.maxWidth / math.max(1, values.length);
                  return BarChart(
                    duration: motionDuration(context, const Duration(milliseconds: 200)),
                    BarChartData(
                      alignment: BarChartAlignment.spaceAround,
                      maxY: maximum <= 0 ? 1 : maximum * 1.04,
                      gridData: const FlGridData(show: false),
                      titlesData: const FlTitlesData(show: false),
                      borderData: FlBorderData(show: false),
                      barTouchData: BarTouchData(
                        touchExtraThreshold: EdgeInsets.symmetric(
                          horizontal: slot / 2,
                          vertical: widget.height,
                        ),
                        touchTooltipData: BarTouchTooltipData(
                          getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                              null,
                        ),
                        touchCallback: (event, response) => _select(
                          event.isInterestedForInteractions
                              ? response?.spot?.touchedBarGroupIndex
                              : null,
                        ),
                      ),
                      barGroups: [
                        for (var i = 0; i < doubles.length; i++)
                          BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                // Un día sin gasto sigue siendo una marca visible.
                                toY: math.max(doubles[i], maximum * .03),
                                width: math.max(2, slot * .62),
                                color: i == focus
                                    ? scheme.primary
                                    : scheme.outline,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(2.5),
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
        ),
        const SizedBox(height: 6),
        Semantics(
          liveRegion: true,
          child: Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}
