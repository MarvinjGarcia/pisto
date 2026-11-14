import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../motion/motion.dart';

/// «Desliza para actualizar» con la marca: en lugar del círculo de Material,
/// asoma una moneda de Pisto. Mientras se arrastra crece; al soltar, gira sobre
/// su canto como una moneda lanzada hasta que llegan los datos, y luego se va.
///
/// Por dentro sigue siendo un `RefreshIndicator`: el gesto, la accesibilidad y
/// el aviso al lector de pantalla son los de Flutter. Con «reducir animaciones»
/// la moneda aparece y desaparece sin girar.
class PistoRefresh extends StatefulWidget {
  const PistoRefresh({super.key, required this.onRefresh, required this.child});
  final RefreshCallback onRefresh;
  final Widget child;

  @override
  State<PistoRefresh> createState() => _PistoRefreshState();
}

class _PistoRefreshState extends State<PistoRefresh>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  RefreshIndicatorStatus? _status;

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!reduceMotion(context)) _spin.repeat();
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        // Termina la vuelta en curso en lugar de cortarse de golpe.
        _spin.animateTo(1).then((_) {
          if (mounted) _spin.value = 0;
        });
      }
    }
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
        RefreshIndicator.noSpinner(
          onRefresh: _refresh,
          onStatusChange: (value) {
            if (mounted && value != _status) setState(() => _status = value);
          },
          child: widget.child,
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
                child: AnimatedScale(
                  scale: visible ? (full ? 1 : .7) : .4,
                  duration: motionDuration(context, PistoMotion.springDuration),
                  curve: PistoMotion.spring,
                  child: AnimatedBuilder(
                    animation: _spin,
                    builder: (context, child) {
                      // Gira sobre su canto: se estrecha y se ensancha.
                      final turn = math.cos(_spin.value * 2 * math.pi);
                      return Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.diagonal3Values(
                          math.max(.08, turn.abs()),
                          1,
                          1,
                        ),
                        child: child,
                      );
                    },
                    child: const _Coin(),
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

/// La moneda: disco del color de acción, canto de tinta y una «p».
class _Coin extends StatelessWidget {
  const _Coin();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.primary,
        shape: BoxShape.circle,
        border: Border.all(color: scheme.onPrimary, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .12),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Text(
        'p',
        style: TextStyle(
          color: scheme.onPrimary,
          fontSize: 20,
          height: 1,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
