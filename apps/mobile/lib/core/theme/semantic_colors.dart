import 'package:flutter/material.dart';

/// Colores con significado financiero, separados del color de marca:
/// el ingreso va en verde, el gasto en el color de texto normal y el rojo se
/// reserva para saldos negativos y errores.
@immutable
class PistoColors extends ThemeExtension<PistoColors> {
  const PistoColors({required this.income, required this.negative});
  final Color income, negative;

  static const light = PistoColors(
    income: Color(0xFF1D7A50),
    negative: Color(0xFFB8352A),
  );
  static const dark = PistoColors(
    income: Color(0xFF55C48C),
    negative: Color(0xFFFF8F80),
  );

  /// Funciona también en pruebas con un `MaterialApp` sin esta extensión.
  static PistoColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<PistoColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  PistoColors copyWith({Color? income, Color? negative}) => PistoColors(
    income: income ?? this.income,
    negative: negative ?? this.negative,
  );

  @override
  PistoColors lerp(ThemeExtension<PistoColors>? other, double t) =>
      other is! PistoColors
      ? this
      : PistoColors(
          income: Color.lerp(income, other.income, t)!,
          negative: Color.lerp(negative, other.negative, t)!,
        );
}
