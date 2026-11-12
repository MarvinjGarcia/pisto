import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../motion/motion.dart';
import '../theme/semantic_colors.dart';
import 'chart_format.dart';

/// Gasto acumulado del mes en curso contra el del mes anterior, día a día.
///
/// El mes en curso es la línea continua en tinta, hasta hoy y con un punto; el
/// anterior, una línea discontinua más suave que sigue hasta el final del mes y
/// enseña dónde acabó. Sin ejes ni cuadrícula: la cifra y la comparación van en
/// el texto que lo acompaña. Un pago grande se ve como un escalón, no como una
/// barra que aplasta al resto.
///
/// [current] y [previous] son acumulados: el elemento `i` es lo gastado hasta el
/// día `i + 1` (inclusive). [days] es la duración del mes en curso y fija el eje.
class PaceChart extends StatelessWidget {
  const PaceChart({
    super.key,
    required this.current,
    required this.days,
    required this.semanticLabel,
    this.previous,
    this.height = 112,
  });

  final List<BigInt> current;
  final List<BigInt>? previous;
  final int days;
  final String semanticLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = PistoColors.of(context);
    final ink = scheme.onSurface;
    final ring = Theme.of(context).scaffoldBackgroundColor;
    final now = [for (final value in current) drawValue(value)];
    final before = [for (final value in previous ?? const <BigInt>[]) drawValue(value)];
    final top = [...now, ...before].fold<double>(0, math.max);
    // Un poco de aire arriba para que el último punto no toque el borde.
    final maxY = top <= 0 ? 1.0 : top * 1.12;
    final last = now.length - 1;
    // El mes anterior se corta donde acaba este (p. ej. 31 días frente a 30).
    final cut = math.min(before.length, days);

    return SizedBox(
      height: height,
      // El dibujo es decorativo para lectores de pantalla: la comparación va en
      // el texto de al lado y aquí solo se describe lo que se ve.
      child: Semantics(
        label: semanticLabel,
        image: true,
        child: ExcludeSemantics(
          child: LineChart(
            duration: motionDuration(context, const Duration(milliseconds: 200)),
            LineChartData(
              minX: 1,
              maxX: days.toDouble(),
              minY: 0,
              maxY: maxY,
              clipData: const FlClipData.all(),
              gridData: const FlGridData(show: false),
              titlesData: const FlTitlesData(show: false),
              borderData: FlBorderData(
                show: true,
                border: Border(bottom: BorderSide(color: colors.line)),
              ),
              lineTouchData: const LineTouchData(enabled: false),
              lineBarsData: [
                if (cut > 0)
                  LineChartBarData(
                    spots: [
                      for (var i = 0; i < cut; i++)
                        FlSpot(i + 1.0, before[i]),
                    ],
                    color: colors.lineStrong,
                    barWidth: 1.6,
                    dashArray: const [3, 4],
                    isCurved: false,
                    dotData: const FlDotData(show: false),
                  ),
                if (now.isNotEmpty)
                  LineChartBarData(
                    spots: [
                      for (var i = 0; i < now.length; i++)
                        FlSpot(i + 1.0, now[i]),
                    ],
                    color: ink,
                    barWidth: 2.2,
                    isStrokeCapRound: true,
                    isStrokeJoinRound: true,
                    dotData: FlDotData(
                      checkToShowDot: (spot, _) => spot.x == last + 1,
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
