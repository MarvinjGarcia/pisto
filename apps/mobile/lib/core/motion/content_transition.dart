import 'package:flutter/material.dart';

import 'motion.dart';

/// Anima el contenido actual sin conservar copias salientes: los formularios,
/// sus focos y los importes ocultos siguen teniendo una única representación.
class ContentTransition extends StatefulWidget {
  const ContentTransition({
    super.key,
    required this.changeKey,
    required this.child,
    this.order,
    this.offset = const Offset(0, .025),
    this.animateOnMount = false,
  });
  final Object changeKey;
  final int? order;
  final Offset offset;
  final bool animateOnMount;
  final Widget child;

  @override
  State<ContentTransition> createState() => _ContentTransitionState();
}

class _ContentTransitionState extends State<ContentTransition>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, value: 1);
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: PistoMotion.curve,
  );
  Offset _origin = Offset.zero;
  bool _initialized = false;

  void _start({bool backwards = false}) {
    _origin = backwards ? -widget.offset : widget.offset;
    _controller.duration = motionDuration(
      context,
      const Duration(milliseconds: 200),
    );
    if (reduceMotion(context)) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      if (widget.animateOnMount) _start();
    }
    if (reduceMotion(context)) _controller.value = 1;
  }

  @override
  void didUpdateWidget(covariant ContentTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.changeKey != widget.changeKey) {
      _start(
        backwards:
            widget.order != null &&
            oldWidget.order != null &&
            widget.order! < oldWidget.order!,
      );
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween<double>(begin: .35, end: 1).animate(_curve),
    child: SlideTransition(
      position: Tween<Offset>(begin: _origin, end: Offset.zero).animate(_curve),
      child: widget.child,
    ),
  );
}

/// Cambia de altura manteniendo anclado el inicio del bloque y sin rebotes.
class ContentResize extends StatefulWidget {
  const ContentResize({super.key, required this.child});
  final Widget child;
  @override
  State<ContentResize> createState() => _ContentResizeState();
}

class _ContentResizeState extends State<ContentResize> {
  // Mantiene el estado del contenido si cambia la preferencia de accesibilidad.
  final _contentKey = GlobalKey();
  @override
  Widget build(BuildContext context) {
    final content = KeyedSubtree(key: _contentKey, child: widget.child);
    if (reduceMotion(context)) return content;
    return AnimatedSize(
      duration: motionDuration(context, const Duration(milliseconds: 200)),
      curve: PistoMotion.curve,
      alignment: Alignment.topLeft,
      child: content,
    );
  }
}
