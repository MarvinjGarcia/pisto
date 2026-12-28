import 'package:flutter/material.dart';

import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/text.dart';
import '../../core/motion/content_transition.dart';
import '../../core/motion/motion.dart';
import '../categories/category.dart';
import '../categories/category_dot.dart';
import '../categories/category_icons.dart';
import '../categories/category_suggestions.dart';
import '../../core/theme/tokens.g.dart';

/// Visual sections reuse the existing icon catalog; they do not change the
/// user's categories or create a new hierarchy in the database.
Category movementCategoryPresentation(Category category) {
  if (!needsPresentation(category)) return category;
  final suggestion = suggestCategory(category.name, kind: category.kind);
  if (suggestion == null) return category;
  return Category(
    id: category.id,
    name: category.name,
    kind: category.kind,
    color: category.color ?? suggestion.color,
    icon: suggestion.icon,
    archived: category.archived,
  );
}

class MovementCategoryPicker extends StatefulWidget {
  const MovementCategoryPicker({
    super.key,
    required this.categories,
    required this.frequentIds,
    required this.selected,
    required this.onSelected,
  });
  final List<Category> categories;
  final Set<String> frequentIds;
  final String? selected;
  final ValueChanged<String>? onSelected;

  @override
  State<MovementCategoryPicker> createState() => _MovementCategoryPickerState();
}

class _MovementCategoryPickerState extends State<MovementCategoryPicker> {
  String _query = '';
  String? _openGroup;

  String _group(Category category) => categoryIconFor(category.icon).group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = widget.categories
        .map(movementCategoryPresentation)
        .toList();
    final frequent = categories
        .where((c) => widget.frequentIds.contains(c.id))
        .take(6)
        .toList();
    final frequentIds = frequent.map((c) => c.id).toSet();
    final groups = <String, List<Category>>{};
    for (final group in [
      ...categoryIconGroups.where((g) => g != 'General'),
      'General',
    ]) {
      final entries = categories
          .where((c) => !frequentIds.contains(c.id) && _group(c) == group)
          .toList();
      if (entries.isNotEmpty) groups[group] = entries;
    }
    final selectedGroup = categories
        .where((c) => c.id == widget.selected && !frequentIds.contains(c.id))
        .firstOrNull;
    final expanded =
        _openGroup ??
        (selectedGroup != null
            ? _group(selectedGroup)
            : frequent.isEmpty
            ? groups.keys.firstOrNull
            : null);
    final query = normalizeText(_query.trim());
    final results = categories
        .where((c) => normalizeText('${c.name} ${_group(c)}').contains(query))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          enabled: widget.onSelected != null,
          textInputAction: TextInputAction.search,
          onChanged: (value) => setState(() => _query = value),
          onSubmitted: (_) => FocusScope.of(context).unfocus(),
          decoration: const InputDecoration(
            hintText: 'Buscar categoría',
            prefixIcon: Icon(LucideIcons.search),
            isDense: true,
            // Sin etiqueta: relleno propio para que el texto quede centrado.
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          ),
        ),
        const SizedBox(height: 20),
        if (query.isNotEmpty) ...[
          Text('Resultados', style: theme.textTheme.titleSmall),
          const SizedBox(height: 12),
          if (results.isEmpty)
            const Text('No hay categorías para esa búsqueda.')
          else
            _grid(results),
        ] else ...[
          if (frequent.isNotEmpty) ...[
            Text('Más usadas', style: theme.textTheme.titleSmall),
            const SizedBox(height: 12),
            _grid(frequent),
            if (groups.isNotEmpty) const SizedBox(height: 24),
          ],
          if (groups.isNotEmpty) ...[
            Text('Explora por grupo', style: theme.textTheme.titleSmall),
            const SizedBox(height: 10),
            for (final group in groups.entries) ...[
              // Cada grupo es una fila plana (icono, nombre, cuántas y flecha)
              // separada por una línea fina, no una tarjeta con borde.
              Semantics(
                button: true,
                expanded: expanded == group.key,
                child: InkWell(
                  borderRadius: BorderRadius.circular(PistoTokens.radiusMd),
                  onTap: () => setState(
                    () => _openGroup = expanded == group.key ? '' : group.key,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 4,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          categoryIconCatalog
                              .firstWhere((icon) => icon.group == group.key)
                              .icon,
                          size: 22,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            group.key == 'General'
                                ? 'Otras categorías'
                                : group.key,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: expanded == group.key
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                        Text(
                          '${group.value.length}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          expanded == group.key
                              ? LucideIcons.chevronUp
                              : LucideIcons.chevronDown,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              ContentResize(
                key: ValueKey(group.key),
                child: expanded == group.key
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(4, 12, 4, 16),
                        child: _grid(group.value),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              Divider(height: 1, color: theme.colorScheme.outlineVariant),
            ],
          ],
        ],
      ],
    );
  }

  Widget _grid(List<Category> categories) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = scale > 1.4 || constraints.maxWidth < 300 ? 2 : 3;
      final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
      final theme = Theme.of(context);
      return Wrap(
        spacing: 10,
        runSpacing: 12,
        children: [
          for (final category in categories)
            SizedBox(
              width: width,
              child: Semantics(
                button: true,
                selected: widget.selected == category.id,
                label: category.name,
                excludeSemantics: true,
                child: Material(
                  color: widget.selected == category.id
                      ? theme.colorScheme.surfaceContainerHighest
                      : Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(PistoTokens.radiusLg),
                    side: widget.selected == category.id
                        ? BorderSide(
                            color: theme.colorScheme.onSurface,
                            width: 1.5,
                          )
                        : BorderSide.none,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: ValueKey('movement-category-${category.id}'),
                    onTap: widget.onSelected == null
                        ? null
                        : () {
                            FocusScope.of(context).unfocus();
                            widget.onSelected!(category.id);
                          },
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
                      child: Column(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              AnimatedScale(
                                scale: widget.selected == category.id
                                    ? 1.06
                                    : 1,
                                duration: motionDuration(
                                  context,
                                  const Duration(milliseconds: 180),
                                ),
                                curve: PistoMotion.curve,
                                child: CategoryDot(
                                  category: category,
                                  size: 56,
                                ),
                              ),
                              if (widget.selected == category.id)
                                Positioned(
                                  right: -5,
                                  bottom: -3,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.onSurface,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(3),
                                      child: Icon(
                                        LucideIcons.check,
                                        size: 14,
                                        color: theme.colorScheme.surface,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            category.name,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

const movementCategoryAllKey = ValueKey<String>('movement-category-all');

/// Las categorías en una fila de chips que se desliza, las más usadas primero,
/// como en la hoja de Registrar. «Ver todas», junto al título, abre el selector
/// completo con búsqueda y grupos.
class CategoryChipRow extends StatelessWidget {
  const CategoryChipRow({
    super.key,
    required this.categories,
    required this.frequentIds,
    required this.selected,
    required this.onSelected,
    this.label = 'Categoría',
    this.shown = 8,
  });

  /// Ya ordenadas: las más usadas primero.
  final List<Category> categories;
  final Set<String> frequentIds;
  final String? selected;
  final ValueChanged<String>? onSelected;
  final String label;
  final int shown;

  @override
  Widget build(BuildContext context) {
    final all = categories.map(movementCategoryPresentation).toList();
    final row = all.take(shown).toList();
    // La elegida desde «Todas» se trae al frente para que se vea.
    final picked = all.where((c) => c.id == selected).firstOrNull;
    if (picked != null && !row.contains(picked)) row.insert(0, picked);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            if (all.length > row.length)
              TextButton.icon(
                key: movementCategoryAllKey,
                onPressed: onSelected == null ? null : () => _openAll(context),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(LucideIcons.layoutGrid, size: 16),
                label: Text('Ver todas (${all.length})'),
              ),
          ],
        ),
        const SizedBox(height: 4),
        SizedBox(
          // Crece con la letra grande para que los nombres no se corten.
          height: math.max(44, MediaQuery.textScalerOf(context).scale(14) + 30),
          child: ListView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            children: [
              for (final category in row) ...[
                _CategoryChip(
                  category: category,
                  selected: category.id == selected,
                  onTap: onSelected == null
                      ? null
                      : () {
                          FocusScope.of(context).unfocus();
                          onSelected!(category.id);
                        },
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openAll(BuildContext context) async {
    final id = await showCategoryPicker(
      context,
      categories: categories,
      frequentIds: frequentIds,
      selected: selected,
    );
    if (id != null) onSelected?.call(id);
  }
}

/// El selector completo de categorías (búsqueda, más usadas y grupos) en su
/// hoja. Lo usan Registrar y el filtro de Movimientos. Devuelve la elegida.
Future<String?> showCategoryPicker(
  BuildContext context, {
  required List<Category> categories,
  required Set<String> frequentIds,
  required String? selected,
}) {
  FocusScope.of(context).unfocus();
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .8,
      maxChildSize: .95,
      builder: (_, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text('Categorías', style: Theme.of(sheet).textTheme.titleLarge),
          const SizedBox(height: 16),
          MovementCategoryPicker(
            categories: categories,
            frequentIds: frequentIds,
            selected: selected,
            onSelected: (id) => Navigator.pop(sheet, id),
          ),
        ],
      ),
    ),
  );
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.category,
    required this.selected,
    required this.onTap,
  });
  final Category category;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: category.name,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: motionDuration(context, const Duration(milliseconds: 160)),
        decoration: BoxDecoration(
          // La elegida, en tinta; las demás, blancas sobre el papel.
          color: selected ? scheme.onSurface : scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: ValueKey('movement-category-${category.id}'),
            borderRadius: BorderRadius.circular(999),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(5, 5, 14, 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CategoryDot(category: category, size: 30),
                  const SizedBox(width: 8),
                  Text(
                    category.name,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: selected ? scheme.surface : scheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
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
