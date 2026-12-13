import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';

const movementTypeSelectorKey = ValueKey<String>('movement-type-selector');

ValueKey<String> movementTypeOptionKey(String kind) =>
    ValueKey<String>('movement-type-$kind');

/// Selector principal del alta de movimientos: tres píldoras, la elegida en
/// tinta (la misma selección que los chips y la barra inferior). Son tres
/// destinos estables y caben en una fila; con letra grande pasan a la línea de
/// abajo en lugar de apilarse en tarjetas.
class MovementTypeSelector extends StatelessWidget {
  const MovementTypeSelector({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final String selected;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) {
    const options = [
      ('expense', 'Gasto'),
      ('income', 'Ingreso'),
      ('transfer', 'Transferencia'),
    ];
    final scheme = Theme.of(context).colorScheme;
    final index = options.indexWhere((o) => o.$1 == selected);
    // Un riel hundido con una píldora blanca que se desliza, con resorte, hasta
    // el tipo elegido.
    return Semantics(
      key: movementTypeSelectorKey,
      container: true,
      label: 'Tipo de movimiento',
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
                  alignment: Alignment(index - 1.0, 0),
                  duration: motionDuration(context, PistoMotion.springDuration),
                  curve: PistoMotion.spring,
                  child: FractionallySizedBox(
                    widthFactor: 1 / options.length,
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
                for (final (kind, label) in options)
                  Expanded(
                    child: _MovementTypeOption(
                      kind: kind,
                      label: label,
                      selected: selected == kind,
                      enabled: onSelected != null,
                      onTap: () => onSelected?.call(kind),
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

class _MovementTypeOption extends StatelessWidget {
  const _MovementTypeOption({
    required this.kind,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String kind, label;
  final bool selected, enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shape = BorderRadius.circular(12);
    return Semantics(
      key: movementTypeOptionKey(kind),
      button: true,
      selected: selected,
      enabled: enabled,
      label: label,
      child: Opacity(
        opacity: enabled || selected ? 1 : .5,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: shape,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: selected
                          ? scheme.onSurface
                          : scheme.onSurfaceVariant,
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
