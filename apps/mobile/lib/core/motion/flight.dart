import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'motion.dart';

/// Hace volar una copia de [child] desde [from] (coordenadas globales) hasta
/// donde esté [target] en cada cuadro, por encima de todo lo demás.
///
/// Sirve para unir dos sitios que no son páginas (una fila y la hoja de su
/// detalle), donde la animación «Hero» de Flutter no funciona. Como el destino
/// se vuelve a medir en cada cuadro, el vuelo alcanza a una hoja que todavía
/// está subiendo. Traza un arco suave (sube un poco a mitad de camino).
///
/// Con «reducir animaciones», o si no hay destino, no vuela: termina en el acto.
/// Mientras dura, [flying] vale `true` para que el destino real se oculte y no
/// se vea doble.
Future<void> flyBetween({
  required BuildContext context,
  required Rect from,
  required GlobalKey target,
  required Widget child,
  required ValueNotifier<bool> flying,
  Duration duration = const Duration(milliseconds: 460),
}) async {
  if (reduceMotion(context)) {
    flying.value = false;
    return;
  }
  final overlay = Overlay.of(context);
  final controller = AnimationController(vsync: overlay, duration: duration);
  Rect local(Rect global) {
    final box = overlay.context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return global;
    final origin = box.globalToLocal(global.topLeft);
    return origin & global.size;
  }

  final entry = OverlayEntry(
    builder: (_) => AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final box = target.currentContext?.findRenderObject() as RenderBox?;
        final to = box != null && box.attached && box.hasSize
            ? box.localToGlobal(Offset.zero) & box.size
            : from;
        final t = Curves.easeInOutCubic.transform(controller.value);
        final lift = math.sin(t * math.pi) * 28;
        final rect = Rect.lerp(
          local(from),
          local(to),
          t,
        )!.shift(Offset(0, -lift));
        return Positioned.fromRect(
          rect: rect,
          child: IgnorePointer(
            child: FittedBox(
              child: SizedBox.fromSize(size: from.size, child: child),
            ),
          ),
        );
      },
    ),
  );
  flying.value = true;
  overlay.insert(entry);
  try {
    await controller.forward().orCancel;
  } on TickerCanceled {
    // La pantalla se fue a mitad del vuelo: no hay nada que terminar.
  } finally {
    entry.remove();
    controller.dispose();
    flying.value = false;
  }
}

/// Marca de dónde puede despegar un vuelo, por un identificador (el de un
/// movimiento, por ejemplo). A diferencia de una `GlobalKey`, tolera que la
/// misma marca exista dos veces a la vez (una fila que se cruza con su nueva
/// versión): manda la última que apareció.
class FlightAnchor extends StatefulWidget {
  const FlightAnchor({super.key, required this.id, required this.child});
  final String id;
  final Widget child;

  static final Map<String, _FlightAnchorState> _anchors = {};

  /// El rectángulo global de la marca [id], o `null` si no está en pantalla.
  static Rect? rectOf(String id) {
    final state = _anchors[id];
    if (state == null || !state.mounted) return null;
    final box = state.context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  State<FlightAnchor> createState() => _FlightAnchorState();
}

class _FlightAnchorState extends State<FlightAnchor> {
  @override
  void initState() {
    super.initState();
    FlightAnchor._anchors[widget.id] = this;
  }

  @override
  void didUpdateWidget(FlightAnchor old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      if (FlightAnchor._anchors[old.id] == this) {
        FlightAnchor._anchors.remove(old.id);
      }
      FlightAnchor._anchors[widget.id] = this;
    }
  }

  @override
  void dispose() {
    if (FlightAnchor._anchors[widget.id] == this) {
      FlightAnchor._anchors.remove(widget.id);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
