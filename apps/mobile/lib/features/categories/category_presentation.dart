import '../merchants/merchant.dart';
import 'category.dart';
import 'category_icons.dart';
import 'category_suggestions.dart';

/// Cómo se dibuja una categoría en todas las pantallas: conserva el icono y el
/// color elegidos y, si falta alguno, propone uno por nombre. Los nombres
/// desconocidos usan un icono de gasto o ingreso; los de un comercio con logo
/// («Amazon») siguen sin icono, y [CategoryDot] dibuja el logo. No modifica la categoría
/// guardada. Así un mismo movimiento se ve igual en Inicio, Movimientos y las
/// gráficas.
Category presentedCategory({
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
  final branded = merchantOf(category?.name ?? name)?.logo != null;
  return Category(
    id: category?.id ?? id ?? '',
    name: category?.name ?? name,
    kind: category?.kind ?? kind,
    color: category?.color ?? suggestion?.color,
    icon: branded
        ? genericCategoryIcon
        : suggestion?.icon ?? (kind == 'income' ? 'banknote' : 'receipt'),
    archived: category?.archived ?? false,
  );
}
