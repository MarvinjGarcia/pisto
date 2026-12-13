import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../brand/brand_paths.g.dart';
import '../brand/pisto_logo.dart';
import '../motion/motion.dart';

/// Clave de la «p» que baja al deslizar (para las pruebas).
const pistoRefreshMarkKey = ValueKey<String>('pisto-refresh-mark');

/// «Desliza para actualizar» con la marca: en lugar del círculo de Material,
/// baja la «p» de Pisto en un círculo de tinta. Mientras se arrastra asoma y
/// gira con el dedo; al soltar, gira hasta que llegan los datos, termina su
/// vuelta, rebota y se va.
///
/// Por dentro sigue siendo un `RefreshIndicator`: el gesto, la accesibilidad y
/// el aviso al lector de pantalla son los de Flutter. Con «reducir animaciones»
/// la «p» aparece y desaparece sin girar.
class PistoRefresh extends StatefulWidget {
  const PistoRefresh({super.key, required this.onRefresh, required this.child});
  final RefreshCallback onRefresh;
  final Widget child;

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

  /// Cuánto se ha jalado (en píxeles): la «p» gira con el dedo.
  final _pull = ValueNotifier<double>(0);
  RefreshIndicatorStatus? _status;

  @override
  void dispose() {
    _spin.dispose();
    _bounce.dispose();
    _pull.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final still = reduceMotion(context);
    if (!still) _spin.repeat();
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
    if (notification is OverscrollNotification) {
      _pull.value = math.max(0, _pull.value - notification.overscroll);
    } else if (notification is ScrollUpdateNotification) {
      final pixels = notification.metrics.pixels;
      _pull.value = pixels < 0
          ? -pixels
          : math.max(0, _pull.value - (notification.scrollDelta ?? 0));
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final visible =
        status == RefreshIndicatorStatus.drag ||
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
              }
              setState(() => _status = value);
            },
            child: widget.child,
          ),
        ),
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
                  // Baja desde arriba, como si la arrastrara el dedo.
                  offset: visible ? Offset.zero : const Offset(0, -1.2),
                  duration: motionDuration(context, PistoMotion.springDuration),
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

/// La «p» de Pisto en papel sobre un círculo de tinta, como el icono de la app.
class _Mark extends StatelessWidget {
  const _Mark({super.key, required this.turns, required this.pull});

  /// Solo gira la «p»; el círculo y su sombra se quedan quietos.
  final Animation<double> turns;

  /// Lo jalado, en píxeles: una vuelta cada 160.
  final ValueListenable<double> pull;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: scheme.onSurface,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .16),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: RotationTransition(
        turns: turns,
        child: ValueListenableBuilder<double>(
          valueListenable: pull,
          builder: (context, value, child) => Transform.rotate(
            // Quieta si se pidió reducir animaciones.
            angle: reduceMotion(context) ? 0 : value / 160 * 2 * math.pi,
            child: child,
          ),
          child: CustomPaint(painter: _IsotypePainter(scheme.surface)),
        ),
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
