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
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // También reacciona si la persona cambia el ajuste con el bloque a la vista.
    if (reduceMotion(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Container(
          width: widget.circle ? widget.height : widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: color.withValues(alpha: .55 + .45 * _controller.value),
            shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: widget.circle
                ? null
                : BorderRadius.circular(widget.radius),
          ),
        ),
      ),
    );
  }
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
