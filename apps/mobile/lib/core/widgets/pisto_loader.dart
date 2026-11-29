import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../motion/motion.dart';

/// El indicador de carga de Pisto, en lugar del círculo de Material.
///
/// Es la moneda de la marca (el punto de la i, la de «Junta pisto»): a partir
/// de 24 puntos, tres monedas caen una tras otra y se apilan, como en el frasco
/// del juego; la pila se desvanece y vuelve a empezar. Más pequeño (dentro de
/// un botón o un aviso), una sola moneda gira sobre su canto. Con «reducir
/// animaciones», la pila quieta.
///
/// Toma el color del icono del contexto (tinta sobre el papel, el texto del
/// botón dentro de un botón) salvo que se le dé [color].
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
    duration: const Duration(milliseconds: 1500),
  );

  bool get _small => widget.size < 24;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _loop
        ..stop()
        // La pila completa, quieta (la moneda pequeña, de frente).
        ..value = _small ? 0 : .7;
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
    final color =
        widget.color ??
        IconTheme.of(context).color ??
        theme.colorScheme.onSurface;
    return Semantics(
      label: widget.label,
      liveRegion: true,
      child: SizedBox.square(
        dimension: widget.size,
        // Lo que cae no se sale de su recuadro (no tapa lo de arriba).
        child: ClipRect(
          child: CustomPaint(
            painter: _small
                ? _SpinPainter(_loop, color)
                : _StackPainter(_loop, color, theme.scaffoldBackgroundColor),
          ),
        ),
      ),
    );
  }
}

/// Tres monedas de canto que caen y se apilan.
class _StackPainter extends CustomPainter {
  _StackPainter(this.loop, this.ink, this.paper) : super(repaint: loop);
  final Animation<double> loop;
  final Color ink, paper;

  /// Un poco corridas, como una pila de verdad.
  static const _shift = [-.05, .06, -.02];

  @override
  void paint(Canvas canvas, Size size) {
    final t = loop.value;
    final w = size.width * .74, h = size.height * .28;
    final step = h * .72;
    // Al final de cada vuelta la pila se apaga para volver a empezar.
    final fade = 1 - const Interval(.84, 1, curve: Curves.easeIn).transform(t);
    for (var i = 0; i < 3; i++) {
      final start = i * .2;
      final local = ((t - start) / .26).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final rest = size.height - h / 2 - 1 - i * step;
      // Cae desde arriba, dentro de su propio recuadro.
      final from = h * .5;
      final y = from + (rest - from) * Curves.bounceOut.transform(local);
      final appear = (local * 4).clamp(0.0, 1.0);
      final alpha = appear * fade;
      final center = Offset(size.width / 2 + _shift[i] * size.width, y);
      final coin = Rect.fromCenter(center: center, width: w, height: h);
      canvas
        ..drawOval(
          coin.translate(0, h * .22),
          Paint()..color = ink.withValues(alpha: ink.a * .45 * alpha),
        )
        ..drawOval(coin, Paint()..color = ink.withValues(alpha: ink.a * alpha))
        ..drawOval(
          coin.deflate(h * .32),
          Paint()
            ..color = paper.withValues(alpha: .5 * alpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1, h * .14),
        );
    }
  }

  @override
  bool shouldRepaint(_StackPainter old) =>
      old.ink != ink || old.paper != paper || old.loop != loop;
}

/// Una moneda que gira sobre su canto: se estrecha y se ensancha.
class _SpinPainter extends CustomPainter {
  _SpinPainter(this.loop, this.ink) : super(repaint: loop);
  final Animation<double> loop;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final spin = loop.value * 2 * math.pi;
    final turn = math.max(.14, math.cos(spin).abs());
    final side = math.sin(spin).sign;
    final r = size.shortestSide / 2 - .5;
    final center = size.center(Offset.zero);
    canvas
      ..drawOval(
        Rect.fromCenter(
          center: center.translate(side * (1 - turn) * r * .3, 0),
          width: 2 * r * turn + 1,
          height: 2 * r,
        ),
        Paint()..color = ink.withValues(alpha: ink.a * .45),
      )
      ..drawOval(
        Rect.fromCenter(center: center, width: 2 * r * turn, height: 2 * r),
        Paint()..color = ink,
      );
  }

  @override
  bool shouldRepaint(_SpinPainter old) => old.ink != ink || old.loop != loop;
}
