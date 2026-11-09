import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/tokens.g.dart';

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
    return Semantics(
      key: movementTypeSelectorKey,
      container: true,
      label: 'Tipo de movimiento',
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (kind, label) in options)
            _MovementTypeOption(
              kind: kind,
              label: label,
              selected: selected == kind,
              enabled: onSelected != null,
              onTap: () => onSelected?.call(kind),
            ),
        ],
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
    final shape = BorderRadius.circular(PistoTokens.radiusPill);
    return Semantics(
      key: movementTypeOptionKey(kind),
      button: true,
      selected: selected,
      enabled: enabled,
      label: label,
      child: AnimatedContainer(
        duration: motionDuration(context, PistoMotion.fast),
        curve: PistoMotion.curve,
        decoration: BoxDecoration(
          color: selected ? scheme.onSurface : scheme.surface,
          borderRadius: shape,
          border: Border.all(
            color: selected ? scheme.onSurface : scheme.outlineVariant,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: shape,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: selected ? scheme.surface : scheme.onSurface,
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
