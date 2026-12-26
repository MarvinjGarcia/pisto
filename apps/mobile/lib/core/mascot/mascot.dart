import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../brand/pisto_logo.dart';
import '../motion/motion.dart';
import 'mascot_store.dart';

export 'mascot_store.dart';

/// Lo que está haciendo la mascota, según dónde aparece. El nombre de cada
/// pose es también el de su imagen en `assets/mascots/<mascota>/`.
enum MascotPose {
  /// Bienvenida, «aún no hay movimientos» y el saludo de temporada.
  hello,

  /// Búsquedas sin resultados y al recargar.
  search,

  /// «Agrega tu primera cuenta».
  card,

  /// Sin conexión o error del servidor.
  offline,

  /// El servidor acaba de despertar: llegan los datos.
  yawn,

  /// Primer movimiento y logros, y cuando termina una espera.
  celebrate,

  /// Una semana seguida registrando, y al terminar de recargar.
  wink,

  /// Mientras duerme el servidor, y nada pendiente (cuentas archivadas vacías).
  sleep,

  /// Estadísticas o categorías sin datos.
  think,
}

/// Las temporadas que tienen versión propia del saludo, por mascota. A Guara
/// le falta la de verano (la que se hizo le tapaba un ojo).
const _seasonal = {
  MascotKind.bony: {'navidad', 'patrio', 'verano'},
  MascotKind.barrito: {'navidad', 'patrio', 'verano'},
  MascotKind.guara: {'navidad', 'patrio'},
};

/// La imagen de [kind] en [pose]. El saludo se viste de [season] si hay
/// versión para esa mascota.
String mascotAsset(MascotKind kind, MascotPose pose, {String? season}) {
  final dressed =
      pose == MascotPose.hello &&
      season != null &&
      (_seasonal[kind]?.contains(season) ?? false);
  final name = dressed ? 'hello-$season' : pose.name;
  return 'assets/mascots/${kind.name}/$name.png';
}

/// La mascota elegida en una pose. Al aparecer hace su gesto una sola vez
/// (saluda, salta, bosteza…) y se queda quieta: en reposo nada se anima en
/// bucle. La excepción es una espera ([loop]): ahí el movimiento dice que la app
/// sigue trabajando. Lo que flota alrededor (las «z», las burbujas, las monedas)
/// se dibuja aquí. Con «reducir animaciones» aparece ya en el último cuadro. En
/// temporada, el saludo lleva su accesorio.
///
/// Sin [kind] usa la de Apariencia; si la persona eligió no tener mascota, no
/// dibuja nada (ver [MascotStore]).
class PistoMascot extends StatefulWidget {
  const PistoMascot({
    super.key,
    required this.pose,
    this.size = 140,
    this.kind,
    this.season,
    this.animate = true,
    this.loop = false,
  });

  final MascotPose pose;
  final double size;
  final MascotKind? kind;

  /// La temporada que viste; sin ella, la del tema.
  final String? season;

  /// Falso: sin gesto de entrada (en las muestras de Apariencia, por ejemplo).
  final bool animate;

  /// Sigue moviéndose mientras dura una espera: dormida respira y suelta «z»;
  /// buscando, husmea. Las demás poses no tienen vaivén.
  final bool loop;

  @override
  State<PistoMascot> createState() => _PistoMascotState();
}

class _PistoMascotState extends State<PistoMascot>
    with TickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, value: 1);

  /// El vaivén de las esperas; solo existe mientras hace falta.
  AnimationController? _idle;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncLoop();
    if (_started) return;
    _started = true;
    _play();
  }

  @override
  void didUpdateWidget(PistoMascot old) {
    super.didUpdateWidget(old);
    _syncLoop();
    if (old.pose != widget.pose || old.kind != widget.kind) _play();
  }

  void _syncLoop() {
    final cycle = widget.loop && !reduceMotion(context)
        ? MascotMotion.idleCycle(widget.pose)
        : null;
    if (cycle == null) {
      _idle?.dispose();
      _idle = null;
      return;
    }
    final idle = _idle ??= AnimationController(vsync: this);
    if (idle.duration == cycle && idle.isAnimating) return;
    idle
      ..duration = cycle
      ..repeat();
  }

  void _play() {
    if (!widget.animate || reduceMotion(context)) {
      _controller.value = 1;
      return;
    }
    _controller
      ..duration = motionDuration(context, const Duration(milliseconds: 1500))
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _idle?.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = MascotStore.instance;
    final ink = Theme.of(context).colorScheme.onSurface;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final kind = widget.kind ?? store.kind;
        if (kind == null) return const SizedBox.shrink();
        final season =
            widget.season ??
            Theme.of(context).extension<PistoBrandSeason>()?.id;
        final size = widget.size;
        final image = Image.asset(
          mascotAsset(kind, widget.pose, season: season),
          width: size,
          height: size,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          errorBuilder: (context, error, stack) =>
              SizedBox.square(dimension: size),
        );
        return ExcludeSemantics(
          child: SizedBox.square(
            dimension: size,
            child: AnimatedBuilder(
              animation: Listenable.merge([_controller, _idle]),
              child: image,
              builder: (context, child) {
                final idle = _idle?.value;
                final motion = MascotMotion(
                  widget.pose,
                  _controller.value,
                  idle: idle,
                );
                return CustomPaint(
                  foregroundPainter: MascotExtrasPainter(
                    pose: widget.pose,
                    t: _controller.value,
                    idle: idle,
                    ink: ink,
                    kind: kind,
                  ),
                  child: Transform(
                    // Todo el gesto se apoya en los pies (abajo al centro).
                    alignment: Alignment.bottomCenter,
                    transform: Matrix4.identity()
                      ..translateByDouble(
                        motion.dx * size / 200,
                        motion.dy * size / 200,
                        0,
                        1,
                      )
                      ..rotateZ(motion.turn)
                      ..scaleByDouble(
                        motion.scale * motion.widen,
                        motion.scale * motion.stretch,
                        1,
                        1,
                      ),
                    child: child,
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// El gesto de cada pose en el instante [t] (0 a 1): cuánto crece al entrar,
/// salta, se balancea o se estira. Las distancias van sobre 200 de lado.
class MascotMotion {
  MascotMotion(this.pose, this.t, {this.idle});
  final MascotPose pose;
  final double t;

  /// Por dónde va el vaivén de una espera (0 a 1, en vueltas de [idleCycle]);
  /// nulo si no lo hay.
  final double? idle;

  /// Lo que dura una vuelta del vaivén; las poses sin él devuelven nulo.
  static Duration? idleCycle(MascotPose pose) => switch (pose) {
    MascotPose.sleep => const Duration(milliseconds: 3000),
    MascotPose.search => const Duration(milliseconds: 920),
    _ => null,
  };

  /// La respiración: 0 al soltar el aire, 1 con el pecho lleno.
  double get _breath => idle == null || pose != MascotPose.sleep
      ? 0
      : (1 - math.cos(idle! * math.pi * 2)) / 2;

  /// El husmeo, de lado a lado.
  double get _sniff => idle == null || pose != MascotPose.search
      ? 0
      : math.sin(idle! * math.pi * 2);

  /// Lo que queda del gesto: 1 al empezar, 0 al final.
  double get _fade => 1 - Curves.easeOut.transform(t);

  /// Entrada: crece un poco desde los pies.
  double get scale =>
      .86 + .14 * PistoMotion.spring.transform((t / .35).clamp(0.0, 1.0));

  double get dy => switch (pose) {
    // Dos saltos, el segundo más bajo.
    MascotPose.celebrate =>
      -18 * math.sin(t * math.pi * 2).abs() * (1 - t * .7),
    MascotPose.card => -6 * math.sin(t * math.pi) * _fade,
    _ => 0,
  };

  double get dx => switch (pose) {
    MascotPose.search => 5 * math.sin(t * math.pi * 3) * _fade + 6 * _sniff,
    // Un temblor corto: algo no anda.
    MascotPose.offline => 3 * math.sin(t * math.pi * 8) * _fade,
    _ => 0,
  };

  /// Giro en radianes (sobre los pies).
  double get turn => switch (pose) {
    MascotPose.hello => .07 * math.sin(t * math.pi * 4) * _fade,
    MascotPose.wink => .06 * math.sin(t * math.pi * 2) * _fade,
    MascotPose.think => -.04 * math.sin(t * math.pi) * _fade,
    MascotPose.search => .06 * _sniff,
    _ => 0,
  };

  /// Estirón vertical del bostezo; al respirar dormida, baja un poco.
  double get stretch => pose == MascotPose.yawn
      ? 1 + .05 * math.sin((t / .7).clamp(0.0, 1.0) * math.pi)
      : 1 - .035 * _breath;

  /// Y se ensancha apenas.
  double get widen => 1 + .013 * _breath;
}

const _ink = Color(0xFF2A2724);
const _amber = Color(0xFFF2B33D);

/// Lo que flota alrededor de la mascota: las «z» al dormir, las burbujas al
/// pensar y las monedas al celebrar. Aparecen una vez y se quedan; en una espera
/// ([idle]) las «z» suben una tras otra.
class MascotExtrasPainter extends CustomPainter {
  MascotExtrasPainter({
    required this.pose,
    required this.t,
    this.idle,
    this.ink = _ink,
    this.kind,
  });
  final MascotPose pose;
  final double t;
  final double? idle;

  /// El color de las «z», que van sobre el fondo: la tinta del tema.
  final Color ink;
  final MascotKind? kind;

  /// Dónde nacen las «z», según por dónde tiene la cabeza cada una.
  Offset get _zFrom => switch (kind) {
    MascotKind.barrito => const Offset(8, -14),
    MascotKind.guara => const Offset(2, -16),
    _ => Offset.zero,
  };

  void _z(Canvas canvas, Offset at, double s, double alpha) => canvas.drawPath(
    Path()
      ..moveTo(at.dx - s, at.dy - s)
      ..lineTo(at.dx + s, at.dy - s)
      ..lineTo(at.dx - s, at.dy + s)
      ..lineTo(at.dx + s, at.dy + s),
    _line
      ..strokeWidth = 4 + s * .18
      ..color = ink.withValues(alpha: ink.a * alpha),
  );

  Paint get _line => Paint()
    ..color = _ink
    ..style = PaintingStyle.stroke
    ..strokeWidth = 5
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200, size.height / 200);
    switch (pose) {
      case MascotPose.sleep:
        // En pequeño (la píldora de la barra) las «z» serían puntos sueltos.
        if (size.width < 100) break;
        final idle = this.idle;
        for (final (i, base) in const [
          Offset(147, 70),
          Offset(162, 45),
          Offset(180, 18),
        ].indexed) {
          final s = 5.5 + i * 2.6;
          if (idle != null) {
            // Cada una sube en su turno y se apaga arriba.
            final turn = (idle + 1 - i / 3) % 1;
            final alpha = turn < .2
                ? turn / .2
                : ((1 - turn) / .3).clamp(0.0, 1.0);
            _z(
              canvas,
              base + _zFrom + Offset(0, 10 - 12 * turn),
              s,
              alpha * Curves.easeOut.transform(t),
            );
            continue;
          }
          final rise = Curves.easeOut.transform((t - i * .2).clamp(0.0, 1.0));
          if (rise <= 0) continue;
          _z(canvas, base + _zFrom + Offset(0, 10 * (1 - rise)), s, rise);
        }
      case MascotPose.think:
        for (final (i, spot) in const [
          Offset(158, 40),
          Offset(170, 24),
          Offset(184, 6),
        ].indexed) {
          final show = ((t - i * .2) / .2).clamp(0.0, 1.0);
          if (show <= 0) continue;
          final circle = Rect.fromCircle(
            center: spot,
            radius: (3.5 + i * 2.5) * show,
          );
          canvas.drawOval(circle, Paint()..color = Colors.white);
          canvas.drawOval(circle, _line..strokeWidth = 3.5);
        }
      case MascotPose.celebrate:
        final pop = Curves.easeOutBack.transform((t / .6).clamp(0.0, 1.0));
        for (final (i, spot) in const [
          Offset(26, 52),
          Offset(176, 34),
          Offset(184, 86),
        ].indexed) {
          final grow = (pop - i * .12).clamp(0.0, 1.0);
          if (grow <= 0) continue;
          final circle = Rect.fromCircle(center: spot, radius: 8 * grow);
          canvas.drawOval(circle, Paint()..color = _amber);
          canvas.drawOval(circle, _line..strokeWidth = 4);
        }
      default:
        break;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(MascotExtrasPainter old) =>
      old.t != t ||
      old.pose != pose ||
      old.idle != idle ||
      old.ink != ink ||
      old.kind != kind;
}
