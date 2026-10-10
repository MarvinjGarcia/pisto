import 'package:flutter/material.dart';

import 'tokens.g.dart';

/// Colores con significado de Pisto, separados del `ColorScheme` de Material:
/// ingreso en verde, gasto en tinta, rojo solo para saldos negativos y errores,
/// y el texto de acción (amarillo oscuro) para lo que el amarillo de relleno no
/// puede ser: texto sobre papel. Salen de `design/tokens.json`.
@immutable
class PistoColors extends ThemeExtension<PistoColors> {
  const PistoColors(this.palette);
  final PistoPalette palette;

  static const light = PistoColors(PistoTokens.light);
  static const dark = PistoColors(PistoTokens.dark);

  Color get income => palette.income;
  Color get negative => palette.negative;
  Color get expense => palette.expense;

  /// Texto y enlaces de acción: legible sobre el papel, a diferencia del amarillo.
  Color get actionText => palette.actionText;
  Color get surfaceMuted => palette.surfaceMuted;
  Color get line => palette.line;
  Color get lineStrong => palette.lineStrong;

  /// Funciona también en pruebas con un `MaterialApp` sin esta extensión.
  static PistoColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<PistoColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  PistoColors copyWith({PistoPalette? palette}) =>
      PistoColors(palette ?? this.palette);

  @override
  PistoColors lerp(ThemeExtension<PistoColors>? other, double t) =>
      other is! PistoColors
      ? this
      : PistoColors(PistoPalette.lerp(palette, other.palette, t));
}
