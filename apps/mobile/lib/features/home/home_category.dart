import '../categories/category.dart';
import '../categories/category_suggestions.dart';

/// Presentación local del Home: conserva el icono elegido y, si falta, propone
/// uno por nombre. Los nombres desconocidos usan un icono de gasto o ingreso.
/// No modifica la categoría guardada.
Category homeCategory({
  required Category? category,
  required String name,
  required String kind,
  String? id,
}) {
  if (category != null && !needsPresentation(category)) return category;
  final suggestion = suggestCategory(
    category?.name ?? name,
    kind: category?.kind ?? kind,
  );
  return Category(
    id: category?.id ?? id ?? '',
    name: category?.name ?? name,
    kind: category?.kind ?? kind,
    color: category?.color ?? suggestion?.color,
    icon: suggestion?.icon ?? (kind == 'income' ? 'banknote' : 'receipt'),
    archived: category?.archived ?? false,
  );
}
