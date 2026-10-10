import 'package:flutter/material.dart';

import 'category.dart';

/// Círculo de color de una categoría con su icono o, si solo tiene el icono
/// genérico, con su inicial. Es lo que identifica la categoría en listas y
/// selectores sin depender de que el usuario haya elegido un icono.
class CategoryDot extends StatelessWidget {
  const CategoryDot({super.key, required this.category, this.size = 40});
  final Category? category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = category == null
        ? scheme.outline
        : categoryColor(category!.color);
    // El texto y el icono se oscurecen (o aclaran) para leerse sobre su tinte.
    final strong = Color.lerp(base, dark ? Colors.white : Colors.black, .3)!;
    final icon = category?.icon;
    final entry = icon == null || icon == 'tag' ? null : categoryIcons[icon];
    final name = category?.name.trim() ?? '';
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: base.withValues(alpha: .18),
        borderRadius: BorderRadius.circular(size * .36),
      ),
      // Decorativo: la etiqueta accesible es el nombre de la categoría.
      child: ExcludeSemantics(
        child: entry != null
            ? Icon(entry.$2, size: size * .52, color: strong)
            : Text(
                name.isEmpty
                    ? '?'
                    : String.fromCharCode(name.runes.first).toUpperCase(),
                style: TextStyle(
                  color: strong,
                  fontSize: size * .42,
                  fontWeight: FontWeight.w700,
                ),
              ),
      ),
    );
  }
}
