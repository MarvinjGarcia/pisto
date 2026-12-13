import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../mascot/mascot.dart';
import '../motion/motion.dart';

export '../mascot/mascot.dart' show MascotPose;

/// Pila de monedas dibujada con trazos finos: la ilustración de los estados
/// vacíos. Usa colores del tema para verse bien en claro y oscuro y no depende
/// de ninguna imagen.
///
/// Al aparecer, las monedas caen una sobre otra y se asientan con un rebote, y
/// al final brillan los destellos. Se reproduce una sola vez (nada queda
/// animándose en bucle) y con «reducir animaciones» sale ya apilada.
class CoinIllustration extends StatefulWidget {
  const CoinIllustration({super.key, this.size = 112});
  final double size;
  @override
  State<CoinIllustration> createState() => _CoinIllustrationState();
}

class _CoinIllustrationState extends State<CoinIllustration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      _drop.value = 1;
    } else {
      _drop.forward();
    }
  }

  @override
  void dispose() {
    _drop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _drop,
        builder: (context, _) => CustomPaint(
          size: Size.square(widget.size),
          painter: _CoinPainter(
            line: scheme.onSurface.withValues(alpha: .78),
            fill: scheme.surfaceContainerHighest,
            soft: scheme.outlineVariant,
            accent: scheme.primary,
            progress: _drop.value,
          ),
        ),
      ),
    );
  }
}

class _CoinPainter extends CustomPainter {
  _CoinPainter({
    required this.line,
    required this.fill,
    required this.soft,
    required this.accent,
    this.progress = 1,
  });
  final Color line, fill, soft, accent;

  /// 0–1: cuánto ha avanzado la caída de las monedas.
  final double progress;

  /// El avance de la moneda [index] (0 abajo): cada una empieza algo después.
  double _coin(int index) {
    final start = index * .18;
    final local = ((progress - start) / .55).clamp(0.0, 1.0);
    return local;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 112;
    final stroke = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2 * unit
      ..strokeCap = StrokeCap.round;
    final shade = Paint()..color = fill;
    final guide = Paint()
      ..color = soft
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 * unit
      ..strokeCap = StrokeCap.round;
    // Sombra suave en el suelo.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(56 * unit, 98 * unit),
        width: 78 * unit,
        height: 10 * unit,
      ),
      Paint()..color = soft.withValues(alpha: .55),
    );
    // Tres monedas apiladas, vistas en perspectiva: canto y cara superior.
    void coin(double centerY, int index, {bool top = false}) {
      final local = _coin(index);
      if (local <= 0) return;
      // Cae desde arriba y rebota un poco al asentarse.
      final fall = (1 - PistoMotion.spring.transform(local)) * 46;
      centerY -= fall;
      final face = Rect.fromCenter(
        center: Offset(56 * unit, centerY * unit),
        width: 64 * unit,
        height: 22 * unit,
      );
      final edge = face.shift(Offset(0, 9 * unit));
      final body = Path()
        ..moveTo(face.left, face.center.dy)
        ..lineTo(edge.left, edge.center.dy)
        ..arcTo(edge, 3.14159, -3.14159, false)
        ..lineTo(face.right, face.center.dy)
        ..close();
      canvas.drawPath(body, shade);
      canvas.drawPath(body, stroke);
      canvas.drawOval(face, shade);
      canvas.drawOval(face, stroke);
      if (top) {
        // Marca de ceca en la moneda de arriba, con el color de acción.
        canvas.drawOval(
          Rect.fromCenter(
            center: face.center,
            width: 30 * unit,
            height: 10 * unit,
          ),
          Paint()
            ..color = accent
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 * unit,
        );
      }
    }

    coin(80, 0);
    coin(62, 1);
    coin(44, 2, top: true);
    // Destellos: aparecen creciendo cuando la última moneda ya cayó.
    final sparkle = ((progress - .8) / .2).clamp(0.0, 1.0);
    if (sparkle <= 0) return;
    for (final (dx, dy, size) in [(18.0, 28.0, 4.0), (96.0, 40.0, 3.0)]) {
      final r = size * math.sin(sparkle * math.pi / 2);
      final c = Offset(dx * unit, dy * unit);
      canvas.drawLine(
        c.translate(-r * unit, 0),
        c.translate(r * unit, 0),
        guide,
      );
      canvas.drawLine(
        c.translate(0, -r * unit),
        c.translate(0, r * unit),
        guide,
      );
    }
  }

  @override
  bool shouldRepaint(_CoinPainter old) =>
      old.line != line ||
      old.fill != fill ||
      old.soft != soft ||
      old.accent != accent ||
      old.progress != progress;
}

/// Pantalla o sección sin contenido: ilustración, explicación y, si hay algo que
/// hacer, el siguiente paso. Siempre dice qué falta y cómo seguir.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.compact = false,
    this.mascot = MascotPose.search,
  });
  final String title, message;

  /// Qué hace la mascota elegida; sin mascota, la pila de monedas.
  final MascotPose mascot;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Sin ilustración grande, para listas filtradas.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: compact ? 20 : 36,
        horizontal: 12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListenableBuilder(
            listenable: MascotStore.instance,
            builder: (context, _) => MascotStore.instance.kind == null
                ? CoinIllustration(size: compact ? 72 : 112)
                : PistoMascot(pose: mascot, size: compact ? 92 : 140),
          ),
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 16),
            FilledButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}
