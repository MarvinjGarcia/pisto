import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'title_bar.dart';

/// La cabecera de una cuenta o de una categoría por dentro: atrás en un círculo
/// blanco, el título al centro y, a la derecha, editarla o «⋯» con lo demás. Al
/// bajar, la barra fija de la página muestra el nombre.
class DetailHeader extends StatelessWidget {
  const DetailHeader({
    super.key,
    required this.title,
    required this.barTitle,
    this.menu = const [],
    this.editLabel = 'Editar',
    this.onEdit,
  });
  final String title;

  /// Lo que dice la barra fija al bajar.
  final String barTitle;
  final List<(String, VoidCallback)> menu;

  /// El lápiz, en vez de «⋯».
  final VoidCallback? onEdit;
  final String editLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final circle = IconButton.styleFrom(
      fixedSize: const Size.square(44),
      backgroundColor: scheme.surfaceContainerLowest,
      foregroundColor: scheme.onSurface,
    );
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    final bar = TitleBarScope.maybeOf(context);
    if (bar != null && bar.title.value != barTitle) {
      // Fuera de la construcción: avisar a la barra la reconstruye a ella.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) bar.title.value = barTitle;
      });
    }
    return Row(
      children: [
        if (canPop)
          IconButton(
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            style: circle,
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(LucideIcons.chevronLeft, size: 22),
          )
        else
          const SizedBox(width: 44),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ),
        ),
        if (onEdit != null)
          IconButton(
            tooltip: editLabel,
            style: circle,
            onPressed: onEdit,
            icon: const Icon(LucideIcons.pencil, size: 20),
          )
        else if (menu.isEmpty)
          const SizedBox(width: 44)
        else
          PopupMenuButton<int>(
            tooltip: 'Más opciones',
            style: circle,
            icon: const Icon(LucideIcons.ellipsis, size: 22),
            onSelected: (index) => menu[index].$2(),
            itemBuilder: (context) => [
              for (final (index, (label, _)) in menu.indexed)
                PopupMenuItem(value: index, child: Text(label)),
            ],
          ),
      ],
    );
  }
}

/// Un estado en una palabra («Archivada»).
class DetailChip extends StatelessWidget {
  const DetailChip(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
