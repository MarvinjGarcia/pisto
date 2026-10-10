import 'package:flutter/material.dart';

import 'motion.dart';

/// Hace aparecer a [child] con un fundido y un leve ascenso, un poco después
/// cuanto mayor sea [index] (hasta [maxSteps] escalones). Se reproduce una sola
/// vez, cuando el widget nace: úsalo solo para la primera carga de una lista,
/// pasando `enabled: false` a lo que se construya después al desplazarse.
///
/// Sin animaciones si [enabled] es falso o la persona pidió reducir el movimiento.
class StaggeredEntry extends StatefulWidget {
  const StaggeredEntry({
    super.key,
    required this.index,
    required this.child,
    this.enabled = true,
    this.step = const Duration(milliseconds: 45),
    this.maxSteps = 8,
  });
  final int index;
  final Widget child;
  final bool enabled;
  final Duration step;
  final int maxSteps;
  @override
  State<StaggeredEntry> createState() => _StaggeredEntryState();
}

class _StaggeredEntryState extends State<StaggeredEntry>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _progress;
  bool _decided = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_decided) return;
    _decided = true;
    if (!widget.enabled || reduceMotion(context)) return;
    final delay = widget.step * widget.index.clamp(0, widget.maxSteps);
    final total = delay + PistoMotion.standard;
    final controller = AnimationController(vsync: this, duration: total)
      ..forward();
    _controller = controller;
    // El retraso va dentro de la curva, no en un temporizador: no deja nada pendiente.
    _progress = CurvedAnimation(
      parent: controller,
      curve: Interval(
        delay.inMilliseconds / total.inMilliseconds,
        1,
        curve: PistoMotion.curve,
      ),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    if (progress == null) return widget.child;
    return AnimatedBuilder(
      animation: progress,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: progress.value,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - progress.value)),
          child: child,
        ),
      ),
    );
  }
}
