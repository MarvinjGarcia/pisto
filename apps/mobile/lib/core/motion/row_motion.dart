import 'dart:async';

import 'package:flutter/material.dart';

import 'motion.dart';

/// Una fila de lista que entra abriéndose (con [entering], al montarse) o se
/// cierra antes de salir (cuando llega [leaving]: se completa al terminar de
/// cerrarse, y entonces la pantalla la quita de la lista).
///
/// Con «reducir animaciones» ni se abre ni se cierra: aparece y se va en el acto.
class RowMotion extends StatefulWidget {
  const RowMotion({
    super.key,
    required this.child,
    this.entering = false,
    this.leaving,
  });
  final Widget child;
  final bool entering;
  final Completer<void>? leaving;

  @override
  State<RowMotion> createState() => _RowMotionState();
}

class _RowMotionState extends State<RowMotion>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, value: 1);
  late final _size = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.entering && !reduceMotion(context)) {
      _controller
        ..duration = motionDuration(context, const Duration(milliseconds: 360))
        ..forward(from: 0);
    }
    _maybeLeave();
  }

  @override
  void didUpdateWidget(RowMotion old) {
    super.didUpdateWidget(old);
    if (widget.leaving != old.leaving) _maybeLeave();
  }

  Future<void> _maybeLeave() async {
    final leaving = widget.leaving;
    if (leaving == null || leaving.isCompleted) return;
    if (reduceMotion(context)) {
      leaving.complete();
      return;
    }
    _controller.reverseDuration = motionDuration(
      context,
      const Duration(milliseconds: 260),
    );
    try {
      await _controller.reverse().orCancel;
    } on TickerCanceled {
      // Se desmontó a mitad de camino: igual deja seguir a la pantalla.
    }
    if (!leaving.isCompleted) leaving.complete();
  }

  @override
  void dispose() {
    final leaving = widget.leaving;
    if (leaving != null && !leaving.isCompleted) leaving.complete();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
    sizeFactor: _size,
    alignment: Alignment.topCenter,
    child: FadeTransition(
      opacity: _size,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(.06, 0),
          end: Offset.zero,
        ).animate(_size),
        child: widget.child,
      ),
    ),
  );
}
