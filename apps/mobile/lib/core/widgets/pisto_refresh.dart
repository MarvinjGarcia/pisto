import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../brand/brand_paths.g.dart';
import '../brand/pisto_logo.dart';
import '../mascot/mascot.dart';
import '../motion/motion.dart';

/// Clave del círculo que baja al deslizar (para las pruebas).
const pistoRefreshMarkKey = ValueKey<String>('pisto-refresh-mark');

/// En qué va un «desliza para actualizar».
enum RefreshPhase { idle, pulling, loading, done }

/// Lo que lleva un [PistoRefresh], para la pantalla que prefiere contarlo a su
/// manera: en Inicio, la mascota se asoma junto al total ([RefreshPeek]).
class RefreshProgress extends ChangeNotifier {
  RefreshPhase _phase = RefreshPhase.idle;
  double _pull = 0;

  RefreshPhase get phase => _phase;

  /// Cuánto se ha jalado: con 1 ya se puede soltar.
  double get pull => _pull;

  /// La última vez se llegó hasta el final (y no se ha vuelto a jalar).
  bool get finished => _finished;
  bool _finished = false;

  void _set(RefreshPhase phase, double pull) {
    if (phase == _phase && pull == _pull) return;
    _phase = phase;
    _pull = pull;
    if (phase != RefreshPhase.idle) _finished = phase == RefreshPhase.done;
    notifyListeners();
  }
}

/// «Desliza para actualizar» a la manera de Pisto: en lugar del círculo de
/// Material baja uno pequeño con la cara de la mascota, que busca con su lupa
/// (sin mascota, la «p» en un círculo de tinta). Mientras se arrastra asoma y se
/// mece con el dedo; al soltar, busca hasta que llegan los datos, rebota y se va.
///
/// Por dentro sigue siendo un `RefreshIndicator`: el gesto, la accesibilidad y
/// el aviso al lector de pantalla son los de Flutter. Con «reducir animaciones»
/// aparece y desaparece quieto.
class PistoRefresh extends StatefulWidget {
  const PistoRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.progress,
  });
  final RefreshCallback onRefresh;
  final Widget child;

  /// Si la pantalla lo cuenta a su manera, aquí no baja nada.
  final RefreshProgress? progress;

  @override
  State<PistoRefresh> createState() => _PistoRefreshState();
}

class _PistoRefreshState extends State<PistoRefresh>
    with TickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  /// El rebote al terminar.
  late final AnimationController _bounce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  /// Cuánto se ha jalado (en píxeles): se mece con el dedo.
  final _pull = ValueNotifier<double>(0);
  RefreshIndicatorStatus? _status;

  /// Lo que hay que jalar para que al soltar se actualice: un sexto del alto,
  /// lo que pide `RefreshIndicator`.
  double _reach = 120;

  /// Lo que se queda la mascota tras llegar los datos: lo que tarda un guiño.
  static const _goodbye = Duration(milliseconds: 950);
  Timer? _leaving;

  void _tell(RefreshPhase phase) {
    _leaving?.cancel();
    final progress = widget.progress;
    if (progress == null) return;
    progress._set(phase, (_pull.value / _reach).clamp(0.0, 1.0));
    if (phase != RefreshPhase.done) return;
    _leaving = Timer(_goodbye, () => _tell(RefreshPhase.idle));
  }

  @override
  void dispose() {
    _leaving?.cancel();
    _spin.dispose();
    _bounce.dispose();
    _pull.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final still = reduceMotion(context);
    if (!still) _spin.repeat();
    _tell(RefreshPhase.loading);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted && !still) {
        // Termina la vuelta en curso en lugar de cortarse de golpe y rebota
        // antes de irse.
        await _spin.animateTo(1);
        if (mounted) {
          _spin.value = 0;
          HapticFeedback.lightImpact();
          _tell(RefreshPhase.done);
          await _bounce.forward(from: 0);
        }
      }
    }
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    final dragging =
        _status == RefreshIndicatorStatus.drag ||
        _status == RefreshIndicatorStatus.armed;
    if (!dragging) return false;
    _reach = math.max(60, notification.metrics.viewportDimension / 6);
    final pulled = _pull.value > 0;
    if (notification is OverscrollNotification) {
      _pull.value = math.max(0, _pull.value - notification.overscroll);
    } else if (notification is ScrollUpdateNotification) {
      final pixels = notification.metrics.pixels;
      _pull.value = pixels < 0
          ? -pixels
          : math.max(0, _pull.value - (notification.scrollDelta ?? 0));
    }
    if (pulled != _pull.value > 0) setState(() {});
    _tell(RefreshPhase.pulling);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    // `drag` empieza con cualquier arrastre desde arriba, también el que baja por
    // la lista: solo asoma si de verdad se está jalando.
    final visible =
        (status == RefreshIndicatorStatus.drag && _pull.value > 0) ||
        status == RefreshIndicatorStatus.armed ||
        status == RefreshIndicatorStatus.snap ||
        status == RefreshIndicatorStatus.refresh;
    final full = status != RefreshIndicatorStatus.drag;
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: RefreshIndicator.noSpinner(
            onRefresh: _refresh,
            onStatusChange: (value) {
              if (!mounted || value == _status) return;
              if (value == RefreshIndicatorStatus.armed) {
                HapticFeedback.selectionClick();
              }
              if (value == null ||
                  value == RefreshIndicatorStatus.done ||
                  value == RefreshIndicatorStatus.canceled) {
                _pull.value = 0;
                // Si se está despidiendo, se va sola.
                if (widget.progress?.phase != RefreshPhase.done) {
                  _tell(RefreshPhase.idle);
                }
              }
              setState(() => _status = value);
            },
            child: widget.child,
          ),
        ),
        if (widget.progress == null)
          Positioned(
            top: 10,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: AnimatedOpacity(
                  opacity: visible ? 1 : 0,
                  duration: motionDuration(context, PistoMotion.fast),
                  child: AnimatedSlide(
                    // Baja desde arriba, como si lo arrastrara el dedo.
                    offset: visible ? Offset.zero : const Offset(0, -1.2),
                    duration: motionDuration(
                      context,
                      PistoMotion.springDuration,
                    ),
                    curve: PistoMotion.spring,
                    child: AnimatedScale(
                      scale: visible ? (full ? 1 : .8) : .6,
                      duration: motionDuration(
                        context,
                        PistoMotion.springDuration,
                      ),
                      curve: PistoMotion.spring,
                      child: ScaleTransition(
                        scale: _bounce.drive(_BounceTween()),
                        child: _Mark(
                          key: pistoRefreshMarkKey,
                          turns: _spin,
                          pull: _pull,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// La mascota al recargar, cuando la pantalla le guarda un rincón: se asoma
/// desde el borde derecho según se jala, mira el total con su lupa mientras
/// llegan los datos, guiña y se va. No dice nada ni mueve lo demás: es solo una
/// seña de que está buscando.
///
/// Va detrás de lo que tenga encima, así que nunca tapa una cifra. Sin mascota
/// asoma la «p».
class RefreshPeek extends StatelessWidget {
  const RefreshPeek({
    super.key,
    required this.progress,
    required this.ok,
    this.size = 76,
  });
  final RefreshProgress progress;

  /// Si lo último que se pidió llegó: sin eso se va sin guiñar.
  final bool ok;
  final double size;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: ListenableBuilder(
        listenable: Listenable.merge([progress, MascotStore.instance]),
        builder: (context, _) {
          final phase = progress.phase;
          // Escondida del todo; con el dedo, hasta medio cuerpo.
          final out = switch (phase) {
            RefreshPhase.idle => 1.0,
            RefreshPhase.pulling => 1 - .72 * progress.pull,
            RefreshPhase.loading || RefreshPhase.done => 0.0,
          };
          return SizedBox.square(
            dimension: size,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: out),
              duration: motionDuration(
                context,
                phase == RefreshPhase.pulling
                    ? const Duration(milliseconds: 90)
                    : phase == RefreshPhase.idle
                    ? PistoMotion.standard
                    : PistoMotion.springDuration,
              ),
              curve: phase == RefreshPhase.pulling
                  ? Curves.linear
                  : phase == RefreshPhase.idle
                  ? Curves.easeInCubic
                  : PistoMotion.spring,
              child: _figure(context, phase),
              builder: (context, out, child) => out >= 1
                  ? const SizedBox.shrink()
                  : Transform.translate(
                      offset: Offset(size * out, 0),
                      child: Transform.rotate(
                        // Inclinada hacia adentro: se asoma, no está parada.
                        angle: -.17 + .3 * out,
                        alignment: Alignment.bottomRight,
                        child: child,
                      ),
                    ),
            ),
          );
        },
      ),
    ),
  );

  Widget _figure(BuildContext context, RefreshPhase phase) {
    final kind = MascotStore.instance.kind;
    if (kind == null) {
      return Center(child: _InkMark(size: size * .52));
    }
    return Transform.flip(
      // Que mire hacia el total: Guara ya lleva la lupa de ese lado.
      flipX: kind != MascotKind.guara,
      child: PistoMascot(
        pose: progress.finished && ok ? MascotPose.wink : MascotPose.search,
        size: size,
        loop: phase == RefreshPhase.loading,
      ),
    );
  }
}

/// El círculo que baja: la cara de la mascota, que se mece mientras busca, o la
/// «p», que da vueltas.
class _Mark extends StatelessWidget {
  const _Mark({super.key, required this.turns, required this.pull});

  /// Solo se mueve lo de adentro; el círculo y su sombra se quedan quietos.
  final Animation<double> turns;

  /// Lo jalado, en píxeles: una vuelta cada 160.
  final ValueListenable<double> pull;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([turns, pull, MascotStore.instance]),
    builder: (context, _) {
      final turn = reduceMotion(context) ? 0.0 : turns.value + pull.value / 160;
      final kind = MascotStore.instance.kind;
      return kind == null
          ? _InkMark(size: 40, turn: turn)
          : _FaceMark(kind: kind, tilt: .2 * math.sin(turn * 2 * math.pi));
    },
  );
}

BoxShadow get _markShadow => BoxShadow(
  color: Colors.black.withValues(alpha: .16),
  blurRadius: 12,
  offset: const Offset(0, 4),
);

/// La cara de la mascota con su lupa, en un círculo de papel.
class _FaceMark extends StatelessWidget {
  const _FaceMark({required this.kind, required this.tilt});
  final MascotKind kind;
  final double tilt;

  static const _size = 44.0, _zoom = 1.5;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        shape: BoxShape.circle,
        boxShadow: [_markShadow],
      ),
      foregroundDecoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: ClipOval(
        child: Transform.rotate(
          angle: tilt,
          child: OverflowBox(
            maxWidth: _size * _zoom,
            maxHeight: _size * _zoom,
            // De la cabeza al pecho.
            alignment: const Alignment(0, -.78),
            child: Image.asset(
              mascotAsset(kind, MascotPose.search),
              width: _size * _zoom,
              height: _size * _zoom,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
              errorBuilder: (context, error, stack) => const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}

/// La «p» de Pisto en papel sobre un círculo de tinta, como el icono de la app.
class _InkMark extends StatelessWidget {
  const _InkMark({required this.size, this.turn = 0});
  final double size;

  /// En vueltas.
  final double turn;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.onSurface,
        shape: BoxShape.circle,
        boxShadow: [_markShadow],
      ),
      child: Transform.rotate(
        angle: turn * 2 * math.pi,
        child: CustomPaint(painter: _IsotypePainter(scheme.surface)),
      ),
    );
  }
}

final _isotype = parseBrandPath(isotypePathData);

class _IsotypePainter extends CustomPainter {
  _IsotypePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = _isotype.getBounds();
    // La «p» ocupa la mitad del alto y queda centrada por su recuadro.
    final scale = size.height * .5 / bounds.height;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale)
      ..translate(-bounds.center.dx, -bounds.center.dy)
      ..drawPath(_isotype, Paint()..color = color)
      ..restore();
  }

  @override
  bool shouldRepaint(_IsotypePainter old) => old.color != color;
}

/// 1 → 1.22 → 1: crece y vuelve a su tamaño.
class _BounceTween extends Animatable<double> {
  @override
  double transform(double t) => 1 + .22 * math.sin(math.pi * t);
}
