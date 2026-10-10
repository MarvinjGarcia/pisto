import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../motion/motion.dart';
import 'chart_format.dart';

class DonutSlice {
  const DonutSlice({
    required this.label,
    required this.amount,
    required this.color,
  });
  final String label;
  final BigInt amount;
  final Color color;
}

/// Dona fina con un hueco de 2 px entre porciones. Es una vista de
/// «parte del todo» (como mucho seis porciones): las cifras exactas van en la
/// lista que la acompaña, no en el dibujo.
class Donut extends StatelessWidget {
  const Donut({
    super.key,
    required this.slices,
    required this.centerTitle,
    required this.centerCaption,
    required this.semanticLabel,
    this.selected,
    this.onSelected,
    this.size = 148,
  });
  final List<DonutSlice> slices;
  final String centerTitle, centerCaption, semanticLabel;
  final int? selected;
  final ValueChanged<int?>? onSelected;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final positive = [
      for (var i = 0; i < slices.length; i++)
        if (slices[i].amount > BigInt.zero) i,
    ];
    return SizedBox.square(
      dimension: size,
      child: Semantics(
        label: semanticLabel,
        image: true,
        child: ExcludeSemantics(
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                duration: motionDuration(context, const Duration(milliseconds: 220)),
                PieChartData(
                  startDegreeOffset: -90,
                  sectionsSpace: 2,
                  centerSpaceRadius: size / 2 - 24,
                  borderData: FlBorderData(show: false),
                  pieTouchData: PieTouchData(
                    touchCallback: (event, response) {
                      if (onSelected == null ||
                          !event.isInterestedForInteractions) {
                        return;
                      }
                      final index =
                          response?.touchedSection?.touchedSectionIndex;
                      if (index != null &&
                          index >= 0 &&
                          index < positive.length) {
                        onSelected!(positive[index]);
                      }
                    },
                  ),
                  sections: [
                    for (final i in positive)
                      PieChartSectionData(
                        value: drawValue(slices[i].amount),
                        color: slices[i].color,
                        radius: selected == i ? 24 : 20,
                        showTitle: false,
                      ),
                  ],
                ),
              ),
              // El hueco mide size − 48; el texto se reduce antes que desbordar.
              SizedBox(
                width: size - 56,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        centerTitle,
                        maxLines: 1,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        centerCaption,
                        maxLines: 1,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
