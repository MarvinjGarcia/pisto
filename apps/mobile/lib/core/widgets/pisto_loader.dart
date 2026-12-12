import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../motion/motion.dart';

/// El indicador de carga de Pisto, en lugar del círculo de Material.
///
/// A partir de 24 puntos son tres tarjetas, como las de la billetera de
/// Inicio, que se barajan: la de delante sube, pasa atrás y las demás avanzan.
/// Más pequeño (dentro de un botón o un aviso) son tres puntos que saltan uno
/// tras otro. Con «reducir animaciones», las tarjetas apiladas y los puntos
/// quietos.
///
/// Los puntos toman el color del icono del contexto (el texto del botón dentro
/// de un botón) salvo que se le dé [color]; la tarjeta de tinta también.
class PistoLoader extends StatefulWidget {
  const PistoLoader({
    super.key,
    this.size = 32,
    this.color,
    this.label = 'Cargando',
  });

  final double size;
  final Color? color;

  /// Lo que oye un lector de pantalla.
  final String label;

  @override
  State<PistoLoader> createState() => _PistoLoaderState();
}

class _PistoLoaderState extends State<PistoLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  bool get _small => widget.size < 24;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _loop
        ..stop()
        ..value = 0;
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink =
        widget.color ??
        IconTheme.of(context).color ??
        theme.colorScheme.onSurface;
    final still = reduceMotion(context);
    return Semantics(
      label: widget.label,
      liveRegion: true,
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(
          painter: _small
              ? _DotsPainter(_loop, ink, still: still)
              : _ShufflePainter(
                  _loop,
                  widget.color ?? theme.colorScheme.onSurface,
                ),
        ),
      ),
    );
  }
}

/// Un momento del recorrido de una tarjeta: cuánto baja (en fracción del alto),
/// cuánto gira, su escala y qué tan adelante va.
typedef _Pose = ({double at, double y, double turn, double scale, int depth});

/// La de delante sube inclinada, se va atrás más pequeña y avanza poco a poco
/// hasta volver al frente. Cada tarjeta lo recorre con un tercio de desfase.
const List<_Pose> _track = [
  (at: 0, y: .17, turn: 0, scale: 1, depth: 3),
  (at: .12, y: -.12, turn: -7, scale: 1, depth: 3),
  (at: .22, y: -.035, turn: 0, scale: .88, depth: 1),
  (at: .33, y: 0, turn: 0, scale: .88, depth: 1),
  (at: .66, y: .085, turn: 0, scale: .95, depth: 2),
  (at: 1, y: .17, turn: 0, scale: 1, depth: 3),
];

_Pose _poseAt(double t) {
  for (var i = 1; i < _track.length; i++) {
    final a = _track[i - 1], b = _track[i];
    if (t <= b.at) {
      final k = Curves.easeInOut.transform((t - a.at) / (b.at - a.at));
      return (
        at: t,
        y: lerpDouble(a.y, b.y, k)!,
        turn: lerpDouble(a.turn, b.turn, k)!,
        scale: lerpDouble(a.scale, b.scale, k)!,
        depth: a.depth,
      );
    }
  }
  return _track.last;
}

class _ShufflePainter extends CustomPainter {
  _ShufflePainter(this.loop, this.ink) : super(repaint: loop);
  final Animation<double> loop;
  final Color ink;

  static const _green = Color(0xFF2F8F5B), _violet = Color(0xFF7A55D3);

  @override
  void paint(Canvas canvas, Size size) {
    final colors = [ink, _green, _violet];
    final cards = [
      for (var i = 0; i < 3; i++)
        (color: colors[i], pose: _poseAt((loop.value + i / 3) % 1)),
    ]..sort((a, b) => a.pose.depth.compareTo(b.pose.depth));
    final w = size.width * .8, h = size.height * .52;
    for (final card in cards) {
      final pose = card.pose;
      canvas
        ..save()
        ..translate(size.width / 2, size.height * .4 + pose.y * size.height)
        ..rotate(pose.turn * math.pi / 180)
        ..scale(pose.scale);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: w, height: h),
        Radius.circular(size.width * .11),
      );
      canvas
        ..drawRRect(
          rect.shift(Offset(0, size.height * .03)),
          Paint()..color = Colors.black.withValues(alpha: .14),
        )
        ..drawRRect(rect, Paint()..color = card.color);
      // Una raya clara arriba a la izquierda: el nombre de la cuenta.
      final line = Rect.fromLTWH(
        -w / 2 + w * .14,
        -h / 2 + h * .22,
        w * .34,
        math.max(1.5, h * .09),
      );
      final onCard = card.color.computeLuminance() > .5
          ? Colors.black
          : Colors.white;
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(line, Radius.circular(line.height)),
          Paint()..color = onCard.withValues(alpha: .7),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ShufflePainter old) => old.ink != ink || old.loop != loop;
}

/// Tres puntos que saltan uno tras otro, para dentro de un botón.
class _DotsPainter extends CustomPainter {
  _DotsPainter(this.loop, this.ink, {required this.still})
    : super(repaint: loop);
  final Animation<double> loop;
  final Color ink;
  final bool still;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width * .12;
    final gap = (size.width - 6 * r) / 2;
    for (var i = 0; i < 3; i++) {
      // Dos saltos por vuelta, cada punto un poco después del anterior.
      final phase = ((loop.value * 2) - i * .16) % 1;
      final hop = still ? 0.0 : math.sin(phase * math.pi).clamp(0.0, 1.0);
      final x = r + i * (2 * r + gap * .5) + gap * .5;
      canvas.drawCircle(
        Offset(x, size.height / 2 - hop * size.height * .22),
        r,
        Paint()
          ..color = ink.withValues(alpha: ink.a * (still ? .8 : .4 + .6 * hop)),
      );
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) =>
      old.ink != ink || old.loop != loop || old.still != still;
}
