import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../motion/motion.dart';
import '../motion/staggered_entry.dart';
import '../theme/semantic_colors.dart';
import 'chart_format.dart';

/// Lo acumulado en un periodo contra el anterior, día a día, que se dibuja solo.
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
///
/// Movimiento: la línea continua se traza de izquierda a derecha cuando aparece y
/// cada vez que cambian sus datos (otro periodo, otra cuenta, gastos por
/// ingresos); el punto llega al terminar el trazo. La discontinua entra con un
/// fundido cuando llega la comparación, y si con ella cambia la escala, lo ya
/// dibujado se acomoda en vez de saltar. Reconstruir con los mismos datos no
/// repite nada. Con «reducir animaciones» se ve terminada desde el principio.
class PaceChart extends StatefulWidget {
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

  /// Lo que tarda el trazo y, después, lo que tarda el punto en llegar.
  static const traceDuration = Duration(milliseconds: 900);
  static const dotDuration = Duration(milliseconds: 160);

  @override
  State<PaceChart> createState() => _PaceChartState();
}

class _PaceChartState extends State<PaceChart> with TickerProviderStateMixin {
  /// El trazo y, al final, el punto: un solo reloj con dos tramos.
  late final AnimationController _trace = AnimationController(
    vsync: this,
    duration: PaceChart.traceDuration + PaceChart.dotDuration,
    value: 1,
  );

  /// La comparación que llega (su fundido) y la escala que se acomoda.
  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: PistoMotion.standard,
    value: 1,
  );

  static final _traceEnd =
      PaceChart.traceDuration.inMilliseconds /
      (PaceChart.traceDuration + PaceChart.dotDuration).inMilliseconds;
  late final CurvedAnimation _line = CurvedAnimation(
    parent: _trace,
    curve: Interval(0, _traceEnd, curve: PistoMotion.curve),
  );
  late final CurvedAnimation _dot = CurvedAnimation(
    parent: _trace,
    curve: Interval(_traceEnd, 1, curve: Curves.easeOut),
  );
  late final CurvedAnimation _ease = CurvedAnimation(
    parent: _settle,
    curve: PistoMotion.curve,
  );

  /// El tope del eje, de dónde viene y adónde va mientras [_settle] corre.
  late double _topFrom = _topOf(widget), _topTo = _topFrom;

  /// La discontinua es nueva: entra con el fundido de [_settle].
  bool _fadeIn = false;
  bool _started = false;

  /// Un poco de aire arriba para que el último punto no toque el borde.
  static double _topOf(PaceChart chart) {
    final top = [
      ...chart.current,
      ...?chart.previous,
    ].fold<double>(0, (max, value) => math.max(max, drawValue(value)));
    return top <= 0 ? 1.0 : top * 1.12;
  }

  double get _top => lerpDouble(_topFrom, _topTo, _ease.value)!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      // También si la persona cambia el ajuste con la gráfica a la vista.
      _trace.value = 1;
      _settle.value = 1;
    } else if (!_started) {
      // Si nace tapada (bajo la carta del cambio de espacio), espera en
      // blanco y se traza al destaparse.
      final compared = widget.previous != null;
      _trace.value = 0;
      if (compared) {
        _fadeIn = true;
        _settle.value = 0;
      }
      EntryCurtain.whenLifted(() {
        if (!mounted || reduceMotion(context)) return;
        _trace.forward(from: 0);
        if (compared) _settle.forward(from: 0);
      });
    }
    _started = true;
  }

  @override
  void didUpdateWidget(PaceChart old) {
    super.didUpdateWidget(old);
    // Las listas se calculan en cada reconstrucción: lo que cuenta es lo que
    // traen, no que sean el mismo objeto.
    final retrace =
        old.length != widget.length || !listEquals(old.current, widget.current);
    final compared = !listEquals(old.previous, widget.previous);
    if (!retrace && !compared) return;
    final still = reduceMotion(context);
    // Si algo de lo dibujado se queda (la continua, o la discontinua de
    // antes), la escala se acomoda desde donde estaba; si todo es nuevo, salta.
    final stays = !retrace || (!compared && widget.previous != null);
    final shown = _top;
    _topTo = _topOf(widget);
    _topFrom = stays ? shown : _topTo;
    _fadeIn = compared && widget.previous != null;
    if (still) {
      _trace.value = 1;
      _settle.value = 1;
      return;
    }
    if (retrace) _trace.forward(from: 0);
    if (_fadeIn || _topFrom != _topTo) {
      _settle.forward(from: 0);
    } else {
      _settle.value = 1;
    }
  }

  @override
  void dispose() {
    _line.dispose();
    _dot.dispose();
    _ease.dispose();
    _trace.dispose();
    _settle.dispose();
    super.dispose();
  }

  /// Los puntos de una línea hasta el día [upTo] (puede caer entre dos días: el
  /// último tramo se corta ahí, sobre la recta que los une).
  static List<FlSpot> _spots(List<double> values, double upTo) {
    final spots = [const FlSpot(0, 0)];
    for (final (i, value) in values.indexed) {
      final day = i + 1.0;
      if (day <= upTo) {
        spots.add(FlSpot(day, value));
        continue;
      }
      final from = spots.last;
      final part = upTo - from.x;
      if (part > 0) {
        spots.add(FlSpot(upTo, from.y + (value - from.y) * part));
      }
      break;
    }
    return spots;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = PistoColors.of(context);
    final ink = scheme.onSurface;
    final ring = scheme.surfaceContainerLowest;
    final length = widget.length;
    final now = [for (final value in widget.current) drawValue(value)];
    final before = [
      for (final value in widget.previous ?? const <BigInt>[]) drawValue(value),
    ];
    final drawnNow = now.take(length).toList();
    final drawnBefore = before.take(length).toList();

    return SizedBox(
      height: widget.height,
      // El dibujo es decorativo para lectores de pantalla: la comparación va en
      // el texto de al lado y aquí solo se describe lo que se ve.
      child: Semantics(
        label: widget.semanticLabel,
        image: true,
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: Listenable.merge([_trace, _settle]),
            builder: (context, _) {
              final traced = drawnNow.length * _line.value;
              final dot = _dot.value;
              final dashed = _fadeIn ? _ease.value : 1.0;
              return LineChart(
                // El movimiento lo lleva esta clase, cuadro a cuadro.
                duration: Duration.zero,
                LineChartData(
                  minX: 0,
                  maxX: length.toDouble(),
                  minY: 0,
                  maxY: _top,
                  // El punto del último día puede quedar en el borde: no se
                  // recorta.
                  clipData: const FlClipData.none(),
                  gridData: const FlGridData(show: false),
                  titlesData: const FlTitlesData(show: false),
                  borderData: FlBorderData(
                    show: true,
                    border: Border(bottom: BorderSide(color: colors.line)),
                  ),
                  lineTouchData: const LineTouchData(enabled: false),
                  lineBarsData: [
                    if (drawnBefore.isNotEmpty)
                      LineChartBarData(
                        spots: _spots(
                          drawnBefore,
                          drawnBefore.length.toDouble(),
                        ),
                        color: colors.lineStrong.withValues(
                          alpha: colors.lineStrong.a * dashed,
                        ),
                        barWidth: 1.6,
                        dashArray: const [3, 4],
                        isCurved: false,
                        dotData: const FlDotData(show: false),
                      ),
                    if (drawnNow.isNotEmpty && traced > 0)
                      LineChartBarData(
                        spots: _spots(drawnNow, traced),
                        color: ink,
                        barWidth: 2.2,
                        isStrokeCapRound: true,
                        isStrokeJoinRound: true,
                        // El punto llega cuando el trazo ya está entero.
                        dotData: FlDotData(
                          show: dot > 0,
                          checkToShowDot: (spot, _) => spot.x == now.length,
                          getDotPainter: (spot, percent, bar, index) =>
                              FlDotCirclePainter(
                                radius: 4 * dot,
                                color: ink,
                                strokeWidth: 2 * dot,
                                strokeColor: ring,
                              ),
                        ),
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
