import 'package:flutter/material.dart';

import '../../core/widgets/tinted_dot.dart';
import '../merchants/merchant.dart';
import '../merchants/merchant_dot.dart';
import 'category.dart';
import 'category_icons.dart';

/// Círculo de color de una categoría con su icono o, si solo tiene el icono
/// genérico, con su inicial (o su logo, si se llama como un comercio conocido:
/// «Amazon»). Es lo que identifica la categoría en listas y
/// selectores sin depender de que el usuario haya elegido un icono.
class CategoryDot extends StatelessWidget {
  const CategoryDot({
    super.key,
    required this.category,
    this.icon,
    this.size = 40,
  });
  final Category? category;

  /// Un icono del catálogo más preciso que el de la categoría.
  final String? icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final logo = this.icon == null ? merchantOfCategory(category)?.logo : null;
    if (logo != null) return MerchantDot(logo: logo, size: size);
    final base = category == null
        ? Theme.of(context).colorScheme.outline
        : categoryColor(category!.color);
    final icon = this.icon ?? category?.icon;
    final entry = icon == null || icon == genericCategoryIcon
        ? null
        : categoryIconIndex[icon];
    final name = category?.name.trim() ?? '';
    return TintedDot(
      color: base,
      icon: entry?.icon,
      initial: name.isEmpty
          ? '?'
          : String.fromCharCode(name.runes.first).toUpperCase(),
      size: size,
    );
  }
}
