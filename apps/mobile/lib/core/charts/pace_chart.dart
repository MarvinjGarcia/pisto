import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../motion/motion.dart';
import '../theme/semantic_colors.dart';
import 'chart_format.dart';

/// Lo acumulado en un periodo contra el anterior, día a día.
///
/// El periodo que se mira es la línea continua en tinta, hasta donde va y con un
/// punto; el anterior, una línea discontinua más suave que sigue hasta su final y
/// enseña dónde acabó. Sin ejes ni cuadrícula: la cifra y la comparación van en
/// el texto que lo acompaña. Un pago grande se ve como un escalón, no como una
/// barra que aplasta al resto.
///
/// [current] y [previous] son acumulados: el elemento `i` es lo que se llevaba al
/// acabar el día `i + 1`. Las dos líneas salen de cero. [length] son los días del
/// eje.
class PaceChart extends StatelessWidget {
  const PaceChart({
    super.key,
    required this.current,
    required this.length,
    required this.semanticLabel,
    this.previous,
    this.height = 96,
  });

  final List<BigInt> current;
  final List<BigInt>? previous;
  final int length;
  final String semanticLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = PistoColors.of(context);
    final ink = scheme.onSurface;
    final ring = scheme.surfaceContainerLowest;
    final now = [for (final value in current) drawValue(value)];
    final before = [
      for (final value in previous ?? const <BigInt>[]) drawValue(value),
    ];
    final top = [...now, ...before].fold<double>(0, math.max);
    // Un poco de aire arriba para que el último punto no toque el borde.
    final maxY = top <= 0 ? 1.0 : top * 1.12;
    List<FlSpot> spots(List<double> values) => [
      const FlSpot(0, 0),
      for (final (i, value) in values.take(length).indexed)
        FlSpot(i + 1.0, value),
    ];

    return SizedBox(
      height: height,
      // El dibujo es decorativo para lectores de pantalla: la comparación va en
      // el texto de al lado y aquí solo se describe lo que se ve.
      child: Semantics(
        label: semanticLabel,
        image: true,
        child: ExcludeSemantics(
          child: LineChart(
            duration: motionDuration(
              context,
              const Duration(milliseconds: 200),
            ),
            LineChartData(
              minX: 0,
              maxX: length.toDouble(),
              minY: 0,
              maxY: maxY,
              // El punto del último día puede quedar en el borde: no se recorta.
              clipData: const FlClipData.none(),
              gridData: const FlGridData(show: false),
              titlesData: const FlTitlesData(show: false),
              borderData: FlBorderData(
                show: true,
                border: Border(bottom: BorderSide(color: colors.line)),
              ),
              lineTouchData: const LineTouchData(enabled: false),
              lineBarsData: [
                if (before.isNotEmpty)
                  LineChartBarData(
                    spots: spots(before),
                    color: colors.lineStrong,
                    barWidth: 1.6,
                    dashArray: const [3, 4],
                    isCurved: false,
                    dotData: const FlDotData(show: false),
                  ),
                if (now.isNotEmpty)
                  LineChartBarData(
                    spots: spots(now),
                    color: ink,
                    barWidth: 2.2,
                    isStrokeCapRound: true,
                    isStrokeJoinRound: true,
                    dotData: FlDotData(
                      checkToShowDot: (spot, _) => spot.x == now.length,
                      getDotPainter: (spot, percent, bar, index) =>
                          FlDotCirclePainter(
                            radius: 4,
                            color: ink,
                            strokeWidth: 2,
                            strokeColor: ring,
                          ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
