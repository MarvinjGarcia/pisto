import 'package:flutter/material.dart';

import '../../core/text.dart';
import '../../core/motion/content_transition.dart';
import '../../core/motion/motion.dart';
import '../categories/category.dart';
import '../categories/category_dot.dart';
import '../categories/category_icons.dart';
import '../categories/category_suggestions.dart';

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
            prefixIcon: Icon(Icons.search_rounded),
            isDense: true,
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
              Semantics(
                button: true,
                expanded: expanded == group.key,
                child: Material(
                  color: expanded == group.key
                      ? theme.colorScheme.surfaceContainerHighest
                      : theme.colorScheme.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: expanded == group.key
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.outlineVariant,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => setState(
                      () => _openGroup = expanded == group.key ? '' : group.key,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 13,
                        horizontal: 14,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surface,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              categoryIconCatalog
                                  .firstWhere((icon) => icon.group == group.key)
                                  .icon,
                              size: 21,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              group.key == 'General'
                                  ? 'Otras categorías'
                                  : group.key,
                              style: theme.textTheme.labelLarge,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surface,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              '${group.value.length}',
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            expanded == group.key
                                ? Icons.expand_less
                                : Icons.expand_more,
                            size: 20,
                          ),
                        ],
                      ),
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
              const SizedBox(height: 10),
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
                      : theme.colorScheme.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: widget.selected == category.id
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.outlineVariant,
                      width: widget.selected == category.id ? 1.5 : 1,
                    ),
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
                                        Icons.check,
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
