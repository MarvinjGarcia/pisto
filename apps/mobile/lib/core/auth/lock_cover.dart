import 'package:flutter/material.dart';

import '../motion/motion.dart';

/// Una pantalla de bloqueo sobre lo que protege. Al bloquear tapa en el acto;
/// al desbloquear se desvanece creciendo un poco, como algo que se abre, y deja
/// ver lo de debajo sin corte. Mientras se va ya no recibe toques ni se lee.
/// Con «reducir animaciones» desaparece sin más.
class LockCover extends StatefulWidget {
  const LockCover({super.key, required this.locked, required this.builder});
  final bool locked;

  /// La pantalla de bloqueo. Solo se construye mientras está bloqueado: al
  /// irse se ve tal como quedó.
  final WidgetBuilder builder;

  static const duration = Duration(milliseconds: 440);

  @override
  State<LockCover> createState() => _LockCoverState();
}

class _LockCoverState extends State<LockCover>
    with SingleTickerProviderStateMixin {
  late final _opening = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _last = null);
      }
    });
  Widget? _last;

  @override
  void didUpdateWidget(LockCover old) {
    super.didUpdateWidget(old);
    if (widget.locked) {
      _opening.value = 0;
    } else if (old.locked && _last != null) {
      _opening
        ..duration = motionDuration(context, LockCover.duration)
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _opening.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.locked) _last = widget.builder(context);
    final screen = _last;
    if (screen == null) return const SizedBox.shrink();
    return IgnorePointer(
      ignoring: !widget.locked,
      child: ExcludeSemantics(
        excluding: !widget.locked,
        child: FadeTransition(
          opacity: ReverseAnimation(
            _opening.drive(CurveTween(curve: Curves.easeOut)),
          ),
          child: ScaleTransition(
            scale: _opening.drive(
              Tween(
                begin: 1.0,
                end: 1.14,
              ).chain(CurveTween(curve: PistoMotion.travel)),
            ),
            child: screen,
          ),
        ),
      ),
    );
  }
}
