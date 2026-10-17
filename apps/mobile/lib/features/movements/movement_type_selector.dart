import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';

const movementTypeSelectorKey = ValueKey<String>('movement-type-selector');

ValueKey<String> movementTypeOptionKey(String kind) =>
    ValueKey<String>('movement-type-$kind');

/// Selector principal del alta de movimientos. Son tres destinos estables, así
/// que se muestran juntos como tarjetas y no como etiquetas filtrables.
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
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.35;
    const options = [
      ('expense', 'Gasto', Icons.arrow_upward_rounded),
      ('income', 'Ingreso', Icons.arrow_downward_rounded),
      ('transfer', 'Transferencia', Icons.swap_horiz_rounded),
    ];

    return Semantics(
      key: movementTypeSelectorKey,
      container: true,
      label: 'Tipo de movimiento',
      child: stacked
          ? Column(
              children: [
                for (var i = 0; i < options.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _MovementTypeOption(
                    kind: options[i].$1,
                    label: options[i].$2,
                    icon: options[i].$3,
                    selected: selected == options[i].$1,
                    enabled: onSelected != null,
                    horizontal: true,
                    onTap: () => onSelected?.call(options[i].$1),
                  ),
                ],
              ],
            )
          : Row(
              children: [
                for (var i = 0; i < options.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _MovementTypeOption(
                      kind: options[i].$1,
                      label: options[i].$2,
                      icon: options[i].$3,
                      selected: selected == options[i].$1,
                      enabled: onSelected != null,
                      onTap: () => onSelected?.call(options[i].$1),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _MovementTypeOption extends StatelessWidget {
  const _MovementTypeOption({
    required this.kind,
    required this.label,
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.horizontal = false,
  });

  final String kind, label;
  final IconData icon;
  final bool selected, enabled, horizontal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantic = PistoColors.of(context);
    final accent = switch (kind) {
      'income' => semantic.income,
      'expense' => semantic.expense,
      _ => scheme.onSurfaceVariant,
    };
    final foreground = selected ? accent : scheme.onSurfaceVariant;
    final duration = motionDuration(context, PistoMotion.fast);

    return Semantics(
      key: movementTypeOptionKey(kind),
      button: true,
      selected: selected,
      enabled: enabled,
      label: label,
      child: AnimatedScale(
        duration: duration,
        curve: PistoMotion.curve,
        scale: selected ? 1 : .98,
        child: AnimatedContainer(
          duration: duration,
          curve: PistoMotion.curve,
          height: horizontal ? 54 : 78,
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: .11)
                : scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? accent : scheme.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: enabled ? onTap : null,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontal ? 16 : 6,
                  vertical: horizontal ? 7 : 6,
                ),
                child: horizontal
                    ? Row(
                        children: [
                          _TypeIcon(
                            icon: icon,
                            color: accent,
                            selected: selected,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              label,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: foreground,
                              ),
                            ),
                          ),
                          if (selected)
                            Icon(Icons.check_rounded, color: accent, size: 20),
                        ],
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _TypeIcon(
                            icon: icon,
                            color: accent,
                            selected: selected,
                          ),
                          const SizedBox(height: 7),
                          Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: foreground,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TypeIcon extends StatelessWidget {
  const _TypeIcon({
    required this.icon,
    required this.color,
    required this.selected,
  });

  final IconData icon;
  final Color color;
  final bool selected;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: motionDuration(context, PistoMotion.fast),
    width: 30,
    height: 30,
    decoration: BoxDecoration(
      color: color.withValues(alpha: selected ? .18 : .08),
      shape: BoxShape.circle,
    ),
    child: Icon(icon, size: 18, color: color),
  );
}
