import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../motion/motion.dart';

/// La escena de la temporada en Inicio: pinos con luces en Navidad, la bandera en
/// septiembre y un atardecer de playa en Semana Santa. Se levanta de detrás de la
/// tarjeta que sigue al total, que hace de suelo: su borde de abajo queda siempre
/// tapado. Lleva los colores y los dos tonos planos de los accesorios de la p.
///
/// [progress] (0 a 1) es la entrada: cada pieza sube y se asienta con un leve
/// rebote; las luces se encienden al final. Con 1 queda quieta.
class SeasonScene extends CustomPainter {
  SeasonScene({required this.season, required this.dark, this.progress = 1});
  final String? season;
  final bool dark;
  final double progress;

  /// Las medidas del dibujo. Con menos alto se encoge entero, apoyado abajo a la
  /// derecha; con más, no crece.
  static const box = Size(170, 128);

  /// El margen del dibujo a su derecha. No se encoge con él: si lo hiciera, lo de
  /// más a la derecha pasaría del borde de la tarjeta que lo tapa y asomaría por
  /// debajo de su esquina.
  static const _margin = 12.0;

  static bool draws(String? season) =>
      season == 'navidad' || season == 'patrio' || season == 'verano';

  /// Por dónde va un tramo de la entrada que empieza en [from] y dura [length].
  double _at(double from, double length) =>
      ((progress - from) / length).clamp(0.0, 1.0);

  /// Cuánto le falta por subir a una pieza que empieza en [from].
  double _rise(double from) {
    final t = _at(from, .5);
    return t >= 1 ? 0 : (1 - PistoMotion.spring.transform(t)) * 118;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(1.0, size.height / box.height);
    canvas
      ..save()
      // Lo que aún no sube no asoma por debajo de la tarjeta.
      ..clipRect(Rect.fromLTRB(-60, -40, size.width + 40, size.height))
      ..translate(
        size.width - box.width * s - _margin * (1 - s),
        size.height - box.height * s,
      )
      ..scale(s);
    switch (season) {
      case 'navidad':
        _pines(canvas);
      case 'patrio':
        _flags(canvas);
      case 'verano':
        _sunset(canvas);
    }
    canvas.restore();
  }

  /// Dibuja una pieza a la altura que le toca en la entrada.
  void _raised(Canvas c, double from, VoidCallback draw) {
    if (_at(from, .5) <= 0) return;
    c
      ..save()
      ..translate(0, _rise(from));
    draw();
    c.restore();
  }

  // Navidad: tres pinos; el de delante, con luces y estrella.

  static const _gold = Color(0xFFF2B33D), _red = Color(0xFFD94B46);

  /// Un pino de tres pisos con la punta en [top] y el centro en [cx].
  void _pine(
    Canvas c,
    double cx,
    double top,
    double w,
    Color base,
    Color shade,
  ) {
    const bottom = 128.0;
    final h = bottom - top;
    // De abajo arriba, para que cada piso monte sobre el anterior.
    for (final (a, b, k) in const [
      (.44, 1.0, 1.0),
      (.21, .69, .78),
      (.0, .42, .54),
    ]) {
      final y0 = top + h * a, y1 = top + h * b, r = w / 2 * k - 3;
      final tier = Path()
        ..moveTo(cx, y0 + 3)
        ..quadraticBezierTo(cx + r * .42, y0 + (y1 - y0) * .58, cx + r, y1 - 3)
        ..quadraticBezierTo(cx, y1 + h * .05, cx - r, y1 - 3)
        ..quadraticBezierTo(cx - r * .42, y0 + (y1 - y0) * .58, cx, y0 + 3)
        ..close();
      void fill(Color color) => c
        ..drawPath(tier, Paint()..color = color)
        ..drawPath(
          tier,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = 6,
        );
      fill(base);
      c
        ..save()
        ..clipPath(
          Path()
            ..moveTo(cx + r * .12, y0 - 6)
            ..quadraticBezierTo(
              cx + r * .1,
              (y0 + y1) / 2,
              cx + r * .34,
              y1 + 12,
            )
            ..lineTo(cx + w, y1 + 12)
            ..lineTo(cx + w, y0 - 6)
            ..close(),
        );
      fill(shade);
      c.restore();
    }
  }

  /// Un foquito encendido a [on] (0 a 1).
  void _bulb(Canvas c, Offset at, Color color, double on, [double r = 3.1]) {
    if (on <= 0) return;
    // De noche alumbra. Un degradado y no un desenfoque: se dibuja en cada
    // cuadro mientras la lista se mueve.
    if (dark) {
      final glow = r * 4;
      c.drawCircle(
        at,
        glow,
        Paint()
          ..shader = ui.Gradient.radial(
            at,
            glow,
            [
              color.withValues(alpha: .38 * on),
              color.withValues(alpha: .12 * on),
              color.withValues(alpha: 0),
            ],
            const [.15, .5, 1],
          ),
      );
    }
    c.drawCircle(
      at,
      r * (.4 + .6 * Curves.easeOutBack.transform(on)),
      Paint()..color = color.withValues(alpha: on),
    );
  }

  Path _star(Offset o, double r, {double inner = .5, double turn = 0}) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + turn + i * math.pi / 5;
      final k = i.isEven ? r : r * inner;
      final at = o + Offset(math.cos(a), math.sin(a)) * k;
      i == 0 ? p.moveTo(at.dx, at.dy) : p.lineTo(at.dx, at.dy);
    }
    return p..close();
  }

  void _pines(Canvas c) {
    final far = dark
        ? (const Color(0xFF1E3A2C), const Color(0xFF193226))
        : (const Color(0xFFB4D2BD), const Color(0xFFA2C5AE));
    final mid = dark
        ? (const Color(0xFF255A40), const Color(0xFF1E4C35))
        : (const Color(0xFF4E9A6F), const Color(0xFF3F875F));
    final near = dark
        ? (const Color(0xFF2F7F57), const Color(0xFF256847))
        : (const Color(0xFF237048), const Color(0xFF1A5A39));
    _raised(c, .06, () => _pine(c, 66, 68, 42, far.$1, far.$2));
    _raised(c, .14, () => _pine(c, 138, 54, 40, mid.$1, mid.$2));
    _raised(c, .22, () {
      _pine(c, 102, 18, 72, near.$1, near.$2);
      final wire = Paint()
        ..color = (dark ? const Color(0xFF123524) : const Color(0xFF134229))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      const cream = Color(0xFFFFF1CF);
      const swags = [
        (Offset(92, 47), Offset(115, 54), 7.0, [_gold, _red]),
        (Offset(84, 74), Offset(123, 82), 9.0, [cream, _gold, _red]),
        (Offset(75, 101), Offset(130, 106), 9.0, [_red, cream, _gold, cream]),
      ];
      var n = 0;
      for (final (a, b, sag, colors) in swags) {
        final m = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2 + sag * 1.6);
        c.drawPath(
          Path()
            ..moveTo(a.dx, a.dy)
            ..quadraticBezierTo(m.dx, m.dy, b.dx, b.dy),
          wire,
        );
        for (final (i, color) in colors.indexed) {
          final t = (i + .5) / colors.length, u = 1 - t;
          final at = a * (u * u) + m * (2 * u * t) + b * (t * t);
          _bulb(
            c,
            at + const Offset(0, 1.5),
            color,
            _at(.62 + n++ * .035, .08),
          );
        }
      }
      final lit = _at(.56, .16);
      if (lit > 0) {
        const o = Offset(102, 15);
        if (dark) _bulb(c, o, _gold, lit, 6);
        final r = 10.5 * Curves.easeOutBack.transform(lit);
        final star = _star(o, r, inner: .52);
        c
          ..drawPath(star, Paint()..color = _gold)
          ..drawPath(
            star,
            Paint()
              ..color = _gold
              ..style = PaintingStyle.stroke
              ..strokeJoin = StrokeJoin.round
              ..strokeWidth = 3,
          );
      }
    });
  }

  // Septiembre: la bandera y dos banderitas de desfile.

  static const _blue = Color(0xFF22B8D6), _blueDeep = Color(0xFF087F9C);

  /// Una bandera de [w]×[h] con la vara en (0,0) hacia abajo.
  void _flag(
    Canvas c,
    double w,
    double h,
    double pole,
    double wave, {
    bool stars = false,
  }) {
    final amp = h * .1;
    double y(double x) =>
        amp * math.sin(x / w * math.pi * 1.7 + wave) * (.25 + .75 * x / w);
    Path band(double a, double b) {
      final p = Path()..moveTo(0, a * h + y(0));
      for (var x = 0.0; x <= w; x += w / 24) {
        p.lineTo(x, a * h + y(x));
      }
      for (var x = w; x >= -.01; x -= w / 24) {
        p.lineTo(x, b * h + y(x));
      }
      return p..close();
    }

    c.drawPath(band(0, 1), Paint()..color = const Color(0xFFFFFDF8));
    if (!dark) {
      c.drawPath(
        band(0, 1),
        Paint()
          ..color = _blueDeep.withValues(alpha: .28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
    c
      ..drawPath(band(0, 1 / 3), Paint()..color = _blue)
      ..drawPath(band(2 / 3, 1), Paint()..color = _blue);
    if (stars) {
      for (final (dx, dy) in const [
        (.5, .5),
        (.36, .415),
        (.64, .415),
        (.36, .585),
        (.64, .585),
      ]) {
        final x = w * dx;
        c.drawPath(
          _star(Offset(x, h * dy + y(x)), 2.7, inner: .46),
          Paint()..color = _blueDeep,
        );
      }
    }
    // El pliegue: la misma sombra plana de la bandera de la p.
    c
      ..save()
      ..clipPath(band(0, 1));
    final fold = Paint()..color = _blueDeep.withValues(alpha: .2);
    c
      ..drawPath(
        Path()
          ..moveTo(w * .74, -h)
          ..quadraticBezierTo(w * .7, h * .5, w * .8, h * 2)
          ..lineTo(w * .92, h * 2)
          ..quadraticBezierTo(w * .8, h * .5, w * .88, -h)
          ..close(),
        fold,
      )
      ..drawRect(Rect.fromLTWH(0, -h, w * .07, h * 3), fold)
      ..restore();
    final wood = dark ? const Color(0xFFC79A62) : const Color(0xFF9A6B3A);
    c
      ..drawLine(
        const Offset(-1.5, -4),
        Offset(-1.5, pole),
        Paint()
          ..color = wood
          ..strokeWidth = w > 50 ? 3.6 : 2.8
          ..strokeCap = StrokeCap.round,
      )
      ..drawCircle(
        const Offset(-1.5, -5),
        w > 50 ? 3.6 : 2.8,
        Paint()..color = _gold,
      );
  }

  void _flags(Canvas c) {
    // Al entrar ondea y se asienta.
    double wave(double from) =>
        (1 - Curves.easeOut.transform(_at(from, .7))) * 7;
    void put(
      double from,
      Offset top,
      double tilt,
      double w,
      double h, {
      bool stars = false,
    }) {
      _raised(c, from, () {
        c
          ..save()
          ..translate(top.dx, top.dy)
          ..rotate(tilt);
        _flag(c, w, h, 150, wave(from) + top.dx, stars: stars);
        c.restore();
      });
    }

    put(.06, const Offset(55, 68), -.13, 25, 17);
    put(.14, const Offset(128, 72), .13, 30, 20);
    put(.22, const Offset(86, 17), 0, 68, 44, stars: true);
  }

  // Semana Santa y verano: el sol se mete en el mar, con una palmera.

  void _sunset(Canvas c) {
    const o = Offset(92, 88);
    final sun = dark ? const Color(0xFFFF9A7E) : const Color(0xFFFF8A6B);
    _raised(c, .06, () {
      final grow = Curves.easeOut.transform(_at(.3, .5));
      c
        ..drawCircle(
          o,
          42 + 17 * grow,
          Paint()..color = sun.withValues(alpha: dark ? .12 : .18),
        )
        ..drawCircle(
          o,
          42 + 8.5 * grow,
          Paint()..color = sun.withValues(alpha: dark ? .18 : .26),
        )
        ..drawCircle(o, 42, Paint()..color = sun)
        ..save()
        ..clipPath(Path()..addOval(Rect.fromCircle(center: o, radius: 42)))
        ..drawCircle(
          o + const Offset(-9, -7),
          44,
          Paint()..color = const Color(0x33FFE3C9),
        )
        ..restore();
    });
    final sea = dark ? const Color(0xFF2E6F78) : const Color(0xFF87BFC1);
    final deep = dark ? const Color(0xFF235861) : const Color(0xFF5FA5AA);
    _raised(c, .2, () {
      Path water(double y, double from, double to, double phase) {
        final p = Path()..moveTo(from, 128);
        for (var x = from; x <= to; x += 2) {
          final k = math.sin((x - from) / (to - from) * math.pi);
          p.lineTo(
            x,
            y + 2.2 * math.sin(x / 7 + phase) + 22 * math.pow(1 - k, 3),
          );
        }
        return p
          ..lineTo(to, 128)
          ..close();
      }

      c
        ..drawPath(water(94, 26, 150, 0), Paint()..color = sea)
        ..drawPath(water(103, 34, 148, 2), Paint()..color = deep);
    });
    final leaf = dark ? const Color(0xFF3B8C6E) : const Color(0xFF2B7258);
    final leafDeep = dark ? const Color(0xFF2C7058) : const Color(0xFF1E5A45);
    final trunk = dark ? const Color(0xFFB98757) : const Color(0xFF8E5F3B);
    _raised(c, .3, () {
      final sway = .1 * math.sin(_at(.4, .6) * math.pi * 3) * (1 - _at(.4, .6));
      c
        ..save()
        ..translate(138, 128)
        ..rotate(sway);
      c.drawPath(
        Path()
          ..moveTo(-4.5, 0)
          ..quadraticBezierTo(-3, -46, -16, -84)
          ..lineTo(-10.5, -86)
          ..quadraticBezierTo(4, -46, 4.5, 0)
          ..close(),
        Paint()..color = trunk,
      );
      const top = Offset(-13, -86);
      void frond(double angle, double length, double droop, Color color) {
        final d = Offset(math.cos(angle), math.sin(angle));
        final tip = top + d * length + Offset(0, droop);
        final mid = top + d * (length * .55);
        c.drawPath(
          Path()
            ..moveTo(top.dx, top.dy)
            ..quadraticBezierTo(mid.dx, mid.dy - 9, tip.dx, tip.dy)
            ..quadraticBezierTo(mid.dx, mid.dy + 5, top.dx, top.dy + 3)
            ..close(),
          Paint()..color = color,
        );
      }

      frond(-.25, 33, 17, leafDeep);
      frond(math.pi + .25, 35, 17, leafDeep);
      frond(-math.pi / 2 - .5, 25, 5, leafDeep);
      frond(-.62, 36, 8, leaf);
      frond(math.pi + .66, 37, 8, leaf);
      frond(.35, 20, 14, leaf);
      frond(math.pi - .4, 21, 14, leaf);
      final nut = Paint()
        ..color = dark ? const Color(0xFF8A5E3A) : const Color(0xFF6E4526);
      c
        ..drawCircle(top + const Offset(-3, 4), 3, nut)
        ..drawCircle(top + const Offset(3.5, 4.5), 3, nut)
        ..restore();
    });
    final birds = _at(.7, .3);
    if (birds > 0) {
      final ink = Paint()
        ..color = (dark ? const Color(0xFFFFB797) : const Color(0xFF8A4B12))
            .withValues(alpha: .75 * birds)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;
      for (final (x, y, r) in const [(61.0, 34.0, 5.0), (75.0, 24.0, 4.0)]) {
        final dx = -10 * (1 - birds);
        c.drawPath(
          Path()
            ..moveTo(x + dx - r * 1.5, y - r * .5)
            ..quadraticBezierTo(x + dx - r * .6, y - r * .9, x + dx, y)
            ..quadraticBezierTo(
              x + dx + r * .6,
              y - r * .9,
              x + dx + r * 1.5,
              y - r * .5,
            ),
          ink,
        );
      }
    }
  }

  @override
  bool shouldRepaint(SeasonScene old) =>
      old.season != season || old.dark != dark || old.progress != progress;
}
