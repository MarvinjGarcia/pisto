import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../motion/haptics.dart';
import '../motion/motion.dart';

/// Lo que se dice mientras el servidor despierta. La tarjeta de Inicio, la
/// píldora de la barra, la primera carga y los juegos usan las mismas palabras.
abstract final class WakingText {
  static const asleep = 'Pisto se está despertando';
  static const late = 'Pisto sigue dormido';
  static const lateDetail = 'Está tardando más de lo normal';
  static const awake = 'Ya despertó';
  static const fetching = 'Trayendo lo nuevo…';
  static const offline = 'Sin conexión';

  /// El servidor contestó con un error: la conexión está bien.
  static const failed = 'No pudimos actualizar';

  /// Cuánto falta, de 5 en 5 segundos: es una idea, no una promesa. Sin medida
  /// ([time] nulo) no se da una cifra.
  static String left(Duration? time) {
    if (time == null) return 'Puede tardar un minuto';
    final seconds = (time.inMilliseconds / 5000).ceil() * 5;
    if (seconds <= 0) return 'Ya casi…';
    if (seconds > 90) return 'Listo en un par de minutos';
    if (seconds >= 60) return 'Listo en un minuto, más o menos';
    return 'Listo en unos $seconds segundos';
  }

  /// Lo pedido mientras tanto: [then] es «te llevo a Movimientos» o «abro el
  /// registro».
  static String queued(String then, {required bool offline}) =>
      offline ? 'Al volver la conexión $then' : 'Al despertar $then';
}

/// La barra de la espera. Con [value] avanza de forma pareja; sin él (nunca se
/// midió cuánto tarda) un tramo va y viene, sin inventar un porcentaje.
///
/// Es un adorno del texto que lleva al lado: el lector de pantalla no la lee.
class WaitBar extends StatefulWidget {
  const WaitBar({super.key, required this.value, required this.color});
  final double? value;
  final Color color;

  static const height = 8.0;

  @override
  State<WaitBar> createState() => _WaitBarState();
}

class _WaitBarState extends State<WaitBar> with SingleTickerProviderStateMixin {
  late final _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  void _sync() {
    if (widget.value == null && !reduceMotion(context)) {
      if (!_sweep.isAnimating) _sweep.repeat(reverse: true);
    } else {
      _sweep.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(WaitBar old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final track = Theme.of(context).colorScheme.surfaceContainerHighest;
    final value = widget.value;
    Widget painted(double from, double to, [double alpha = 1]) => CustomPaint(
      size: const Size(double.infinity, WaitBar.height),
      painter: _BarPainter(
        track: track,
        fill: widget.color.withValues(alpha: alpha),
        from: from,
        to: to,
      ),
    );
    return ExcludeSemantics(
      child: SizedBox(
        height: WaitBar.height,
        width: double.infinity,
        child: value != null
            ? TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: value),
                // Se actualiza cada segundo: el avance no va a saltos.
                duration: motionDuration(context, const Duration(seconds: 1)),
                curve: value >= .95 ? PistoMotion.curve : Curves.linear,
                builder: (context, to, _) => painted(0, to),
              )
            : reduceMotion(context)
            ? painted(0, 1, .35)
            : AnimatedBuilder(
                animation: _sweep,
                builder: (context, _) {
                  final at = Curves.easeInOut.transform(_sweep.value) * .66;
                  return painted(at, at + .34);
                },
              ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  const _BarPainter({
    required this.track,
    required this.fill,
    required this.from,
    required this.to,
  });
  final Color track, fill;
  final double from, to;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    final area = RRect.fromRectAndRadius(Offset.zero & size, radius);
    canvas
      ..drawRRect(area, Paint()..color = track)
      ..clipRRect(area);
    if (to <= from) return;
    // Nunca más corta que su propio alto: siempre se ve redonda.
    final end = (size.width * to).clamp(size.height, size.width);
    canvas.drawRRect(
      RRect.fromLTRBR(size.width * from, 0, end, size.height, radius),
      Paint()..color = fill,
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.track != track ||
      old.fill != fill ||
      old.from != from ||
      old.to != to;
}

/// «Jugar»: la espera es justo cuando sirven los juegos. En el color de acción,
/// que en la app solo llevan los botones.
class PlayWhileWaiting extends StatelessWidget {
  const PlayWhileWaiting({
    super.key,
    required this.onPressed,
    this.label = 'Jugar',
    this.large = false,
  });
  final VoidCallback onPressed;
  final String label;

  /// Más alto, donde es el único botón (la primera carga).
  final bool large;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme.labelLarge;
    return Semantics(
      button: true,
      label: 'Jugar mientras despierta',
      excludeSemantics: true,
      onTap: onPressed,
      child: FilledButton.icon(
        onPressed: () {
          Haptics.selection();
          onPressed();
        },
        style: FilledButton.styleFrom(
          minimumSize: Size(0, large ? 46 : 36),
          padding: EdgeInsets.fromLTRB(large ? 22 : 12, 0, large ? 26 : 16, 0),
          shape: const StadiumBorder(),
          // Se ve bajo; el dedo tiene los 48 de siempre.
          tapTargetSize: MaterialTapTargetSize.padded,
          visualDensity: VisualDensity.standard,
          textStyle: text?.copyWith(fontSize: large ? 16 : 14.5),
        ),
        icon: Icon(LucideIcons.play, size: large ? 18 : 16),
        label: Text(label),
      ),
    );
  }
}

/// La × que deja de esperar lo que se pidió abrir.
class DropQueued extends StatelessWidget {
  const DropQueued({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Cancelar',
    onPressed: () {
      Haptics.selection();
      onPressed();
    },
    iconSize: 18,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 40, height: 40),
    style: IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
    icon: const Icon(LucideIcons.x),
  );
}
