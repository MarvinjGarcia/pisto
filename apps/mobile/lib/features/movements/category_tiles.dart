import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/motion.dart';
import '../../core/widgets/tinted_dot.dart';
import '../categories/category.dart';
import '../categories/category_dot.dart';
import 'movement_category_picker.dart';
import '../../core/widgets/pressable.dart';

const movementCategoryAllKey = ValueKey<String>('movement-category-all');
const movementCategoryNewKey = ValueKey<String>('movement-category-new');

/// Las categorías más usadas como iconos, en dos filas de cinco, y al final
/// «Todas», que abre el selector completo con búsqueda y grupos. Con [compact]
/// (un teléfono bajo) van en una sola fila que se desliza.
///
/// El orden no cambia al elegir: si la elegida no está entre las que se ven,
/// ocupa el último sitio y las demás se quedan donde estaban.
class CategoryTiles extends StatelessWidget {
  const CategoryTiles({
    super.key,
    required this.categories,
    required this.frequentIds,
    required this.selected,
    required this.onSelected,
    this.suggested = false,
    this.compact = false,
    this.onCreate,
  });

  /// Ya ordenadas: las más usadas primero.
  final List<Category> categories;
  final Set<String> frequentIds;
  final String? selected;

  /// Null mientras se guarda.
  final ValueChanged<String>? onSelected;

  /// La elegida la propuso Pisto (por la nota), no la persona.
  final bool suggested;
  final bool compact;

  /// Crea una categoría con ese nombre y devuelve su id, o null si no se creó.
  final Future<String?> Function(String name)? onCreate;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final columns = large ? 3 : 5;
    final slots = columns * (large ? 3 : 2) - 1;
    final all = categories.map(movementCategoryPresentation).toList();
    final shown = all.take(slots).toList();
    final picked = all.where((c) => c.id == selected).firstOrNull;
    if (picked != null && !shown.contains(picked)) {
      // En la fila que se desliza, al frente: al final no se vería.
      compact ? shown.insert(0, picked) : shown.last = picked;
    }
    final more = all.length > shown.length;
    final tiles = <Widget>[
      for (final category in shown)
        _Tile(
          key: ValueKey('movement-category-${category.id}'),
          name: category.name,
          selected: category.id == selected,
          suggested: suggested && category.id == selected,
          onTap: onSelected == null
              ? null
              : () {
                  FocusScope.of(context).unfocus();
                  onSelected!(category.id);
                },
          child: CategoryDot(category: category, size: _Tile.dot),
        ),
      // Si ya se ven todas no hace falta abrirlas; sí poder añadir otra.
      if (more || onCreate != null)
        _Tile(
          key: more ? movementCategoryAllKey : movementCategoryNewKey,
          name: more ? 'Todas' : 'Nueva',
          semanticLabel: more
              ? 'Ver todas las categorías (${all.length})'
              : 'Nueva categoría',
          onTap: onSelected == null
              ? null
              : () => more ? _openAll(context) : _create(),
          child: _OutlinedIcon(
            more ? LucideIcons.layoutGrid : LucideIcons.plus,
          ),
        ),
    ];
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Categoría',
      child: compact && !large
          ? SizedBox(
              height: _Tile.height,
              child: ListView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                children: [
                  for (final tile in tiles) SizedBox(width: 68, child: tile),
                ],
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < tiles.length; i += columns)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var j = i; j < i + columns; j++)
                        Expanded(
                          child: j < tiles.length
                              ? tiles[j]
                              : const SizedBox.shrink(),
                        ),
                    ],
                  ),
              ],
            ),
    );
  }

  Future<void> _create() async {
    final id = await onCreate?.call('');
    if (id != null) onSelected?.call(id);
  }

  Future<void> _openAll(BuildContext context) async {
    final id = await showCategoryPicker(
      context,
      categories: categories,
      frequentIds: frequentIds,
      selected: selected,
      onCreate: onCreate,
    );
    if (id != null) onSelected?.call(id);
  }
}

class _OutlinedIcon extends StatelessWidget {
  const _OutlinedIcon(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: _Tile.dot,
      height: _Tile.dot,
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant, width: 1.5),
        borderRadius: BorderRadius.circular(_Tile.dot * .36),
      ),
      child: Icon(icon, size: 20, color: scheme.onSurfaceVariant),
    );
  }
}

/// Un icono con su nombre debajo. El elegido lleva un marco de tinta, como la
/// tarjeta de la cuenta elegida, y su nombre en negrita.
class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.name,
    required this.child,
    required this.onTap,
    this.semanticLabel,
    this.selected = false,
    this.suggested = false,
  });
  final String name;
  final String? semanticLabel;
  final Widget child;
  final bool selected, suggested;
  final VoidCallback? onTap;

  static const dot = 40.0;

  /// Con el nombre en dos renglones, a tamaño normal.
  static const height = 82.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = theme.textTheme.labelSmall?.copyWith(
      fontSize: 11.5,
      height: 1.15,
      letterSpacing: 0,
      color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
    );
    final label = name.trim();
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      enabled: onTap != null,
      label:
          '${semanticLabel ?? label}${suggested ? ', sugerida por Pisto' : ''}',
      excludeSemantics: true,
      onTap: onTap,
      child: Sinks(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: height),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(3, 2, 3, 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AnimatedContainer(
                        duration: motionDuration(context, PistoMotion.fast),
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(dot * .36 + 4),
                          border: Border.all(
                            color: selected
                                ? scheme.onSurface
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                        child: child,
                      ),
                      if (suggested)
                        Positioned(
                          right: -4,
                          top: -4,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              LucideIcons.lightbulb,
                              size: 11,
                              color: scheme.onPrimary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  // Una palabra larga («Suscripciones») se encoge un poco en vez
                  // de partirse; varias palabras bajan de renglón.
                  label.contains(' ')
                      ? Text(
                          label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: style,
                        )
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(label, maxLines: 1, style: style),
                        ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// El sitio de los iconos mientras se sabe en qué orden van.
class CategoryTilesSkeleton extends StatelessWidget {
  const CategoryTilesSkeleton({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = TintedDot.tint(Theme.of(context).colorScheme.outline);
    return ExcludeSemantics(
      child: Column(
        children: [
          for (var row = 0; row < (compact ? 1 : 2); row++)
            SizedBox(
              height: _Tile.height,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < 5; i++)
                    Expanded(
                      child: Center(
                        heightFactor: 1,
                        child: Container(
                          width: _Tile.dot,
                          height: _Tile.dot,
                          margin: const EdgeInsets.only(top: 6),
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(
                              _Tile.dot * .36,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
