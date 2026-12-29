import 'package:flutter/material.dart';

import 'motion.dart';

/// Mientras algo tapa la pantalla entera (la carta del cambio de espacio), lo
/// que nace debajo no entra todavía: lo haría sin que nadie lo viera. Espera a
/// que se destape y entonces entra, fila por fila.
abstract final class EntryCurtain {
  static final drawn = ValueNotifier(false);

  /// Llama a [enter] ya o, si algo tapa la pantalla, en cuanto se destape.
  /// Quien espera comprueba al entrar que sigue montado.
  static void whenLifted(VoidCallback enter) {
    if (!drawn.value) return enter();
    void lifted() {
      if (drawn.value) return;
      drawn.removeListener(lifted);
      enter();
    }

    drawn.addListener(lifted);
  }
}

/// Hace aparecer a [child] con un fundido y subiendo a su sitio, un poco después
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
    this.enabledWhen,
    this.step = const Duration(milliseconds: 60),
    this.maxSteps = 8,
  });
  final int index;
  final Widget child;
  final bool enabled;

  /// Como [enabled], pero se pregunta al montarse, no al construir la lista:
  /// en una lista perezosa lo que nace después, al desplazarse, sale de los
  /// mismos widgets y no debe entrar animado.
  final ValueGetter<bool>? enabledWhen;
  final Duration step;
  final int maxSteps;

  /// Desde cuántos píxeles más abajo llega.
  static const rise = 28.0;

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
    if (!(widget.enabledWhen?.call() ?? widget.enabled) ||
        reduceMotion(context)) {
      return;
    }
    final delay = widget.step * widget.index.clamp(0, widget.maxSteps);
    final total = delay + PistoMotion.arriveDuration;
    final controller = AnimationController(vsync: this, duration: total);
    _controller = controller;
    EntryCurtain.whenLifted(() {
      if (mounted) controller.forward();
    });
    // El retraso va dentro de la curva, no en un temporizador: no deja nada pendiente.
    _progress = CurvedAnimation(
      parent: controller,
      curve: Interval(
        delay.inMilliseconds / total.inMilliseconds,
        1,
        curve: PistoMotion.arrive,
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
          offset: Offset(0, StaggeredEntry.rise * (1 - progress.value)),
          child: child,
        ),
      ),
    );
  }
}

/// La primera llegada de una lista: sus partes entran una tras otra cuando por
/// fin tiene qué enseñar, y solo esa vez. Lo que se construya después (al
/// desplazarse, al recargar o al cambiar algo) aparece sin más y conserva su
/// estado: recargar no vuelve a montar nada.
class FirstArrival {
  bool _arrived = false, _settled = false;

  /// Si lo que se monte ahora entra animado: solo en el cuadro de la llegada.
  bool get entering => _arrived && !_settled;

  /// Envuelve los hijos de la lista; [ready] dice si ya hay datos.
  List<Widget> wrap(bool ready, List<Widget> children) {
    if (ready) _arrived = true;
    if (entering) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _settled = true);
    }
    return [
      for (final (index, child) in children.indexed)
        StaggeredEntry(
          // Al llegar los datos entran de nuevo: ahora son las filas de verdad.
          key: ValueKey(('arrival', _arrived, index)),
          index: index,
          // Se pregunta al montarse: la lista es perezosa y lo que nace al
          // desplazarse sale de estos mismos widgets.
          enabledWhen: () => entering,
          child: child,
        ),
    ];
  }
}
