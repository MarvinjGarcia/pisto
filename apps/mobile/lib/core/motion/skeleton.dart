import 'package:flutter/material.dart';

import 'motion.dart';

/// Bloque de carga que pulsa suavemente. Los esqueletos ocupan el lugar y la
/// forma de lo que va a llegar, para que la pantalla no salte al cargar.
/// Con «reducir animaciones» queda quieto.
class Skeleton extends StatefulWidget {
  const Skeleton({
    super.key,
    this.width,
    this.height = 16,
    this.radius = 8,
    this.circle = false,
  });
  final double? width;
  final double height, radius;
  final bool circle;
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // También reacciona si la persona cambia el ajuste con el bloque a la vista.
    if (reduceMotion(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Tinta rebajada sobre blanco: se distingue sobre el papel y sobre las
    // tarjetas, y no se suma cuando dos bloques se tapan.
    final card = scheme.surfaceContainerLowest;
    final base = Color.alphaBlend(scheme.onSurface.withValues(alpha: .1), card);
    final shine = Color.alphaBlend(
      scheme.onSurface.withValues(alpha: .035),
      card,
    );
    final still = reduceMotion(context);
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          // Un brillo que cruza el bloque de izquierda a derecha.
          final x = -1.6 + 3.2 * Curves.easeInOut.transform(_controller.value);
          return Container(
            width: widget.circle ? widget.height : widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              color: base,
              gradient: still
                  ? null
                  : LinearGradient(
                      begin: Alignment(x - .6, -.3),
                      end: Alignment(x + .6, .3),
                      colors: [base, shine, base],
                      stops: const [0, .5, 1],
                    ),
              shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: widget.circle
                  ? null
                  : BorderRadius.circular(widget.radius),
            ),
          );
        },
      ),
    );
  }
}

/// Una tarjeta blanca de carga, con el radio de las tarjetas de la app.
class SkeletonPanel extends StatelessWidget {
  const SkeletonPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(22),
    ),
    child: child,
  );
}

/// Marco de una pantalla que está cargando: un solo anuncio accesible en lugar
/// de decenas de bloques mudos.
class SkeletonPage extends StatelessWidget {
  const SkeletonPage({
    super.key,
    required this.children,
    this.label = 'Cargando…',
  });
  final List<Widget> children;
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    liveRegion: true,
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 96),
      children: children,
    ),
  );
}
