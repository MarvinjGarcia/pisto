import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../motion/motion.dart';

/// De dónde nace la pantalla que se abre: la tarjeta que se acaba de apretar
/// (ver `GrowPageRoute`). Quien abre la pantalla lo recoge una sola vez; si
/// no hay tarjeta reciente, la pantalla entra como cualquier otra.
abstract final class PressOrigin {
  static Rect? _rect;
  static double _radius = 24;
  static DateTime? _at;

  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  /// Lo que dura un toque con lo que pueda esperar antes de abrir.
  static const _fresh = Duration(seconds: 2);

  /// Anota dónde está [context] en pantalla.
  static void mark(BuildContext context, {double radius = 24}) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    _rect = box.localToGlobal(Offset.zero) & box.size;
    _radius = radius;
    _at = clock();
  }

  /// La tarjeta apretada hace un momento y el radio de sus esquinas.
  static (Rect, double)? take() {
    final rect = _rect, at = _at;
    _rect = null;
    _at = null;
    if (rect == null || at == null) return null;
    if (clock().difference(at) > _fresh) return null;
    return (rect, _radius);
  }

  @visibleForTesting
  static void forget() {
    _rect = null;
    _at = null;
    clock = DateTime.now;
  }
}

/// Hace que lo que envuelve **se hunda** mientras se aprieta y, al soltarlo,
/// vuelva con un rebote. Un toque corto también se ve: termina de hundirse
/// antes de soltarse. Solo escucha el dedo: no compite por el toque, así que
/// sirve alrededor de cualquier botón, fila o tarjeta que ya responda por su
/// cuenta.
///
/// Con [grows], además anota de dónde nace la pantalla que abra (ver
/// [PressOrigin]). Con «reducir animaciones» cambia de golpe, sin rebote.
class Sinks extends StatefulWidget {
  const Sinks({
    super.key,
    required this.child,
    this.scale = .94,
    this.grows = false,
    this.radius = 24,
    this.enabled = true,
  });
  final Widget child;

  /// Hasta dónde se encoge: las filas anchas, menos que las tarjetas.
  final double scale;
  final bool grows;

  /// El radio de las esquinas de la tarjeta, para [grows].
  final double radius;
  final bool enabled;

  /// Lo que tarda en hundirse y en volver.
  static const sinkDuration = Duration(milliseconds: 110);
  static const riseDuration = Duration(milliseconds: 460);

  @override
  State<Sinks> createState() => _SinksState();
}

class _SinksState extends State<Sinks> with SingleTickerProviderStateMixin {
  /// 0 suelto, 1 hundido; al volver se pasa un poco de 0 (el rebote).
  late final _press = AnimationController(
    vsync: this,
    lowerBound: -1,
    value: 0,
  );
  bool _down = false;
  TickerFuture? _sinking;
  Offset? _start;

  void _sink() {
    if (_down || !mounted) return;
    _down = true;
    _sinking = _press.animateTo(
      1,
      duration: motionDuration(context, Sinks.sinkDuration),
      curve: Curves.easeOut,
    );
  }

  void _rise() {
    if (!_down) return;
    _down = false;
    void back() {
      if (_down || !mounted) return;
      _press.animateTo(
        0,
        duration: motionDuration(context, Sinks.riseDuration),
        curve: PistoMotion.bounce,
      );
    }

    // Un toque rápido se suelta antes de que se vea: que termine de hundirse.
    if (_press.isAnimating && _press.value < 1) {
      _sinking?.whenCompleteOrCancel(back);
    } else {
      back();
    }
  }

  @override
  void didUpdateWidget(Sinks old) {
    super.didUpdateWidget(old);
    if (!widget.enabled && old.enabled) {
      _down = false;
      _press.value = 0;
    }
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: widget.enabled
        ? (event) {
            _start = event.position;
            if (widget.grows) PressOrigin.mark(context, radius: widget.radius);
            _sink();
          }
        : null,
    // Si el dedo se va (está desplazando la lista), se suelta.
    onPointerMove: (event) {
      final start = _start;
      if (_down &&
          start != null &&
          (event.position - start).distance > kTouchSlop) {
        _rise();
      }
    },
    onPointerUp: (_) => _rise(),
    onPointerCancel: (_) => _rise(),
    child: ScaleTransition(
      scale: _press.drive(Tween(begin: 1, end: widget.scale)),
      child: widget.child,
    ),
  );
}

/// Algo que se puede apretar y no tiene gesto propio: se hunde al tocarlo (ver
/// [Sinks]) y avisa con [onTap].
class Pressable extends StatelessWidget {
  const Pressable({
    super.key,
    required this.child,
    required this.onTap,
    this.grows = false,
    this.radius = 24,
  });
  final Widget child;
  final VoidCallback onTap;

  /// La pantalla que abre nace de esta tarjeta.
  final bool grows;
  final double radius;

  @override
  Widget build(BuildContext context) => Sinks(
    grows: grows,
    radius: radius,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: child,
    ),
  );
}
