import 'package:flutter/material.dart';

import '../motion/motion.dart';

/// Una opción de [PillSegments].
class PillSegment<T> {
  const PillSegment(
    this.value,
    this.label, {
    this.detail,
    this.semanticLabel,
    this.key,
  });
  final T value;
  final String label;

  /// Un dato bajo el nombre («L 14,890.00»).
  final String? detail;

  /// Lo que se lee en voz alta si [label] va abreviado («Transf.»).
  final String? semanticLabel;
  final Key? key;
}

/// Un riel hundido con una píldora blanca que se desliza, con resorte, hasta la
/// opción elegida. Para pocas opciones fijas que caben en una fila: el tipo de
/// movimiento al registrar y el de la lista de Movimientos.
///
/// Con letra grande cada nombre se encoge lo justo para caber entero.
class PillSegments<T> extends StatelessWidget {
  const PillSegments({
    super.key,
    required this.label,
    required this.segments,
    required this.selected,
    required this.onSelected,
  });

  /// Cómo se llama el grupo para los lectores de pantalla.
  final String label;
  final List<PillSegment<T>> segments;
  final T selected;
  final ValueChanged<T>? onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final index = segments.indexWhere((s) => s.value == selected);
    return Semantics(
      container: true,
      label: label,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Stack(
          children: [
            if (index >= 0)
              Positioned.fill(
                child: AnimatedAlign(
                  alignment: Alignment(
                    -1 + 2 * index / (segments.length - 1),
                    0,
                  ),
                  duration: motionDuration(context, PistoMotion.springDuration),
                  curve: PistoMotion.spring,
                  child: FractionallySizedBox(
                    widthFactor: 1 / segments.length,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: scheme.shadow.withValues(alpha: .08),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Row(
              children: [
                for (final segment in segments)
                  Expanded(
                    child: _Option(
                      semanticsKey: segment.key,
                      label: segment.label,
                      detail: segment.detail,
                      semanticLabel: segment.semanticLabel,
                      selected: segment.value == selected,
                      onTap: onSelected == null
                          ? null
                          : () => onSelected!(segment.value),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.semanticsKey,
    required this.label,
    required this.detail,
    required this.semanticLabel,
    required this.selected,
    required this.onTap,
  });
  final Key? semanticsKey;
  final String label;
  final String? detail, semanticLabel;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      key: semanticsKey,
      button: true,
      selected: selected,
      enabled: onTap != null,
      label: [semanticLabel ?? label, ?detail].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: Opacity(
        opacity: onTap != null || selected ? 1 : .5,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: detail == null ? 40 : 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Center(
                  widthFactor: 1,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      children: [
                        Text(
                          label,
                          maxLines: 1,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: selected
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                        if (detail != null)
                          Text(
                            detail!,
                            maxLines: 1,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
