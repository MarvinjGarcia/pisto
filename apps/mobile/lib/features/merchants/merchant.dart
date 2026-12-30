import 'package:flutter/material.dart';

import '../../core/text.dart';
import '../categories/category.dart';
import '../categories/category_suggestions.dart';
import 'merchants.g.dart';

/// Un comercio conocido. Con [logo] se dibuja su silueta; con [icon], un icono
/// del catálogo de categorías más preciso que el de la categoría. La lista sale
/// de `design/merchants` y es la misma que la de la web.
class Merchant {
  const Merchant(this.id, this.words, {this.logo, this.icon});
  final String id;

  /// Cómo aparece en una nota, sin tildes ni signos. Con `$` al final la palabra
  /// debe coincidir completa; sin él basta con que empiece así.
  final List<String> words;
  final MerchantLogo? logo;
  final String? icon;
}

/// La silueta de una marca en las medidas de su cuadro (0 a 100), con su color
/// ya ajustado para leerse sobre fondos claros y oscuros.
class MerchantLogo {
  const MerchantLogo({
    required this.tint,
    required this.light,
    required this.dark,
    required this.path,
  });
  final Color tint, light, dark;
  final String path;

  Color glyph(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  /// El color del que sale el fondo de su cuadro.
  Color base(Brightness brightness) =>
      brightness == Brightness.dark ? dark : tint;
}

/// Busca en una nota lo que nombra una lista. Una sola expresión con un grupo por
/// comercio: se usa en cada fila que se dibuja y así basta una pasada.
class _Finder {
  _Finder(this.list)
    : _pattern = RegExp(
        '(?:^| )(?:${[
          for (final merchant in list) '(${[for (final word in merchant.words) word.endsWith(r'$') ? '${word.substring(0, word.length - 1)}(?= |\$)' : word].join('|')})',
        ].join('|')})',
      );
  final List<Merchant> list;
  final RegExp _pattern;

  Merchant? find(String text) {
    final match = _pattern.firstMatch(text);
    if (match == null) return null;
    for (var i = 0; i < list.length; i++) {
      if (match.group(i + 1) != null) return list[i];
    }
    return null;
  }
}

final _brands = _Finder(merchants), _things = _Finder(commonThings);

/// El comercio que nombra una nota («MC DONALDS SPS» → McDonald's) o `null`. Si
/// nombra varios, el primero: «Uber a Starbucks» es un viaje. Sin comercio, la
/// cosa corriente que nombra («Pollo con papas»).
Merchant? merchantOf(String note) {
  final text = normalizeText(note)
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
  if (text.isEmpty) return null;
  return _brands.find(text) ?? _things.find(text);
}

/// El comercio que da nombre a una categoría sin icono propio: «Amazon» lleva su
/// logo, no una «A».
Merchant? merchantOfCategory(Category? category) {
  if (category == null || !needsPresentation(category)) return null;
  final merchant = merchantOf(category.name);
  return merchant?.logo == null ? null : merchant;
}
