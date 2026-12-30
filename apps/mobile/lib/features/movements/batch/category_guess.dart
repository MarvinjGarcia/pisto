import '../../../core/text.dart';
import '../../categories/category.dart';
import '../../categories/category_icons.dart';
import '../../categories/category_suggestions.dart';
import '../movement_repository.dart';

/// Adivina la categoría de una nota («Uber» → Transporte) con lo que ya se
/// sabe, en este orden:
///
/// 1. La misma nota en movimientos anteriores de ese tipo (la más usada).
/// 2. La primera palabra de la nota en movimientos anteriores («uber centro»
///    → lo que fue «uber aeropuerto»).
/// 3. Una categoría cuyo nombre aparece en la nota («gasolina» → Gasolina).
/// 4. El tema de la nota según el catálogo de iconos («almuerzo» → la
///    categoría con el icono de cubiertos; «KFC» → la que lleva la
///    hamburguesa, si ninguna lleva el pollo).
///
/// Sin pistas, `null`: la persona elige.
class CategoryGuess {
  CategoryGuess({
    required List<Category> categories,
    Iterable<Movement> history = const [],
  }) : _categories = [
         for (final c in categories)
           if (!c.archived) c,
       ] {
    for (final movement in history) {
      if (movement.cancelled) continue;
      final id = movement.data['category_id'] as String?;
      if (id == null || !_categories.any((c) => c.id == id)) continue;
      learn(movement.kind, movement.note, id);
    }
  }

  final List<Category> _categories;
  final _byNote = <String, Map<String, int>>{};
  final _byWord = <String, Map<String, int>>{};

  /// Cuántas veces se usó cada categoría.
  final _uses = <String, int>{};

  /// Iconos que dicen casi lo mismo: quien solo tiene «Comida rápida» lleva
  /// ahí la pizza y el pollo.
  static const _alike = [
    {'hamburger', 'pizza', 'drumstick', 'sandwich'},
    {'cake', 'donut', 'ice-cream-cone'},
  ];

  static String _key(String kind, String text) => '$kind|$text';

  static String _normal(String note) =>
      normalizeText(note)
          .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
          .trim()
          .replaceAll(RegExp(r'\s+'), ' ');

  static String? _firstWord(String normal) {
    final word = normal.split(' ').first;
    return word.length >= 3 && !RegExp(r'^\d+$').hasMatch(word) ? word : null;
  }

  /// Anota que [note] fue a [categoryId] (también lo que se elige en el lote:
  /// la siguiente nota igual ya sale con esa categoría).
  void learn(String kind, String note, String categoryId) {
    _uses[categoryId] = (_uses[categoryId] ?? 0) + 1;
    final normal = _normal(note);
    if (normal.isEmpty) return;
    void add(Map<String, Map<String, int>> map, String key) {
      final counts = map.putIfAbsent(key, () => {});
      counts[categoryId] = (counts[categoryId] ?? 0) + 1;
    }

    add(_byNote, _key(kind, normal));
    if (_firstWord(normal) case final word?) add(_byWord, _key(kind, word));
  }

  String? _top(Map<String, int>? counts) {
    if (counts == null || counts.isEmpty) return null;
    return (counts.entries.toList()..sort((a, b) => b.value - a.value))
        .first
        .key;
  }

  /// El id de la categoría que parece, o `null`.
  String? guess(String note, {required String kind}) {
    final normal = _normal(note);
    if (normal.isEmpty) return null;
    final ofKind = [
      for (final c in _categories)
        if (c.kind == kind) c,
    ];
    if (ofKind.isEmpty) return null;
    final exact = _top(_byNote[_key(kind, normal)]);
    if (exact != null) return exact;
    if (_firstWord(normal) case final word?) {
      final byWord = _top(_byWord[_key(kind, word)]);
      if (byWord != null) return byWord;
    }
    // El nombre de una categoría dentro de la nota (el más largo gana:
    // «comida rápida» antes que «comida»).
    final named = ofKind.where((c) {
      final name = _normal(c.name);
      return name.isNotEmpty &&
          RegExp('(^| )${RegExp.escape(name)}( |\$)').hasMatch(normal);
    }).toList()..sort((a, b) => b.name.length - a.name.length);
    if (named.isNotEmpty) return named.first.id;
    // El tema según el catálogo: la nota y la categoría llevarían el mismo
    // icono («almuerzo» → cubiertos) o, si no, uno parecido («KFC» → la de la
    // hamburguesa) o del mismo grupo («uber» → taxi → la de Transporte); entre
    // varias, la más usada.
    final theme = suggestCategory(note, kind: kind)?.icon;
    if (theme == null || theme == genericCategoryIcon) return null;
    String? icon(Category c) => needsPresentation(c)
        ? suggestCategory(c.name, kind: c.kind)?.icon ?? c.icon
        : c.icon;
    for (final c in ofKind) {
      if (icon(c) == theme) return c.id;
    }
    String? mostUsed(bool Function(String? icon) test) {
      final found = [
        for (final c in ofKind)
          if (icon(c) != genericCategoryIcon && test(icon(c))) c,
      ]..sort((a, b) => (_uses[b.id] ?? 0) - (_uses[a.id] ?? 0));
      return found.firstOrNull?.id;
    }

    final kin = _alike.where((icons) => icons.contains(theme)).firstOrNull;
    final group = categoryIconFor(theme).group;
    return mostUsed((icon) => kin?.contains(icon) ?? false) ??
        mostUsed((icon) => categoryIconFor(icon).group == group);
  }
}
