import 'dart:math';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'category.dart';
import 'category_palette.dart';
import '../../core/widgets/pressable.dart';

/// Los colores de la paleta como círculos tocables. Si el color actual no está
/// en la paleta (una categoría importada, por ejemplo) se ofrece primero como
/// «Actual» para no perderlo sin querer.
class CategorySwatches extends StatelessWidget {
  const CategorySwatches({
    super.key,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
    this.palette = categoryPalette,
    this.cell,
  });
  final String selected;
  final ValueChanged<String> onSelected;
  final bool enabled;
  final List<PaletteColor> palette;

  /// El ancho de cada color, pegado al siguiente; sin él, 44 y separados.
  final double? cell;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = selected.toLowerCase();
    final colors = [
      if (!palette.any((c) => c.hex == value)) PaletteColor(value, 'Actual'),
      ...palette,
    ];
    return Wrap(
      spacing: cell == null ? 4 : 0,
      runSpacing: 4,
      children: [
        for (final color in colors)
          Semantics(
            button: true,
            selected: color.hex == value,
            label: 'Color ${color.name}',
            child: Sinks(
              child: InkResponse(
                radius: 24,
                onTap: enabled ? () => onSelected(color.hex) : null,
                child: SizedBox(
                  width: cell ?? 44,
                  height: 44,
                  child: Center(
                    child: ExcludeSemantics(
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: categoryColor(color.hex),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: color.hex == value
                                ? theme.colorScheme.onSurface
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                        child: color.hex == value
                            ? const Icon(
                                LucideIcons.check,
                                size: 18,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// La paleta entera en las menos filas que se pueda: los colores se acercan hasta
/// donde el dedo todavía acierta.
class SwatchGrid extends StatelessWidget {
  const SwatchGrid({
    super.key,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
  });
  final String selected;
  final ValueChanged<String> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => CategorySwatches(
      selected: selected,
      enabled: enabled,
      cell: (box.maxWidth / (box.maxWidth / 38).floor()).floorToDouble(),
      onSelected: onSelected,
    ),
  );
}

/// Una paleta corta en una sola fila si cabe; si no, en dos. Nunca queda un color
/// cortado o fuera de la vista.
class SwatchRow extends StatelessWidget {
  const SwatchRow({
    super.key,
    required this.palette,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
  });
  final List<PaletteColor> palette;
  final String selected;
  final ValueChanged<String> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final known = palette.any((c) => c.hex == selected.toLowerCase());
      final share = (box.maxWidth / (palette.length + (known ? 0 : 1)))
          .floorToDouble();
      // Más juntos que esto ya cuesta acertar con el dedo.
      final fits = share >= 40;
      return CategorySwatches(
        palette: palette,
        selected: selected,
        enabled: enabled,
        cell: fits ? min(share, 52) : null,
        onSelected: onSelected,
      );
    },
  );
}
