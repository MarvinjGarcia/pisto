import 'dart:math' as math;

import 'package:flutter/material.dart';

/// El adorno de la temporada en Inicio, alrededor de la mascota (junto al
/// total): copos de nieve en Navidad, banderines azul y blanco en septiembre y
/// un sol en verano. Va detrás, con el color [ink] y poca opacidad, para no
/// competir con el saldo. Sin temporada no pinta nada.
///
/// [progress] (0 a 1) es la entrada: los copos bajan un poco, los banderines se
/// despliegan y el sol sale. Con 1 queda quieto.
class SeasonDecor extends CustomPainter {
  SeasonDecor({
    required this.season,
    required this.ink,
    this.progress = 1,
    this.strength = 1,
  });

  final String? season;
  final Color ink;
  final double progress;

  /// Cuánto más fuerte que el trazo base (sobre el papel hace falta más).
  final double strength;

  double _a(double alpha) => (alpha * strength).clamp(0.0, 1.0);

  static bool decorates(String? season) =>
      season == 'navidad' || season == 'patrio' || season == 'verano';

  @override
  void paint(Canvas canvas, Size size) {
    switch (season) {
      case 'navidad':
        _snow(canvas, size);
      case 'patrio':
        _bunting(canvas, size);
      case 'verano':
        _sun(canvas, size);
    }
  }

  // Posiciones fijas (relativas) para que el adorno no cambie al redibujar.
  static const _flakes = [
    (.58, .18, 7.0),
    (.72, .40, 5.0),
    (.86, .22, 9.0),
    (.64, .66, 6.0),
    (.80, .80, 8.0),
    (.94, .56, 5.0),
    (.50, .88, 4.5),
    (.92, .92, 4.0),
    (.42, .30, 4.0),
  ];

  void _snow(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = ink.withValues(alpha: _a(.24))
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (final (i, (x, y, r)) in _flakes.indexed) {
      // Cada copo entra un poco después del anterior.
      final t = ((progress - i * .05) / .6).clamp(0.0, 1.0);
      if (t <= 0) continue;
      final at = Offset(size.width * x, size.height * y - 14 * (1 - t));
      paint.color = ink.withValues(alpha: _a(.24 * t));
      for (var k = 0; k < 3; k++) {
        final a = k * math.pi / 3;
        final d = Offset(math.cos(a), math.sin(a)) * r;
        canvas.drawLine(at - d, at + d, paint);
      }
    }
  }

  void _bunting(Canvas canvas, Size size) {
    const blue = Color(0xFF22B8D6);
    final reach = size.width * Curves.easeOut.transform(progress);
    if (reach <= 0) return;
    final string = Paint()
      ..color = ink.withValues(alpha: _a(.35))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    // La cuerda cuelga un poco entre las esquinas.
    const sag = 7.0;
    double yAt(double x) =>
        3 + sag * math.sin(math.pi * (x / size.width).clamp(0.0, 1.0));
    final path = Path()..moveTo(0, yAt(0));
    for (var x = 0.0; x <= reach; x += 6) {
      path.lineTo(x, yAt(x));
    }
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, reach, size.height));
    canvas.drawPath(path, string);
    const step = 22.0, w = 13.0, h = 13.0;
    var index = 0;
    for (var x = 14.0; x + w < size.width; x += step, index++) {
      if (x > reach) break;
      final top = yAt(x + w / 2);
      final flag = Path()
        ..moveTo(x, top)
        ..lineTo(x + w, top)
        ..lineTo(x + w / 2, top + h)
        ..close();
      canvas.drawPath(
        flag,
        Paint()
          ..color = (index.isEven ? blue : Colors.white).withValues(alpha: .9),
      );
      // Sobre el papel, el banderín blanco necesita su filo.
      canvas.drawPath(
        flag,
        Paint()
          ..color = ink.withValues(alpha: _a(.3))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.restore();
  }

  void _sun(Canvas canvas, Size size) {
    final rise = Curves.easeOutBack.transform(progress.clamp(0.0, 1.0));
    // Arriba a la derecha, detrás de la mascota: sale subiendo un poco.
    final center = Offset(size.width - 22, 22 + 16 * (1 - rise));
    final paint = Paint()..color = ink.withValues(alpha: _a(.16));
    canvas.drawCircle(center, 15, paint);
    final rays = Paint()
      ..color = ink.withValues(alpha: _a(.16))
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var k = 0; k < 9; k++) {
      final a = k * math.pi * 2 / 9;
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(center + d * 21, center + d * (25 + 4 * rise), rays);
    }
  }

  @override
  bool shouldRepaint(SeasonDecor old) =>
      old.season != season ||
      old.ink != ink ||
      old.progress != progress ||
      old.strength != strength;
}
