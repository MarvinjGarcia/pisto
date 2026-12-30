import 'package:flutter/material.dart';

/// Círculo de color con su icono o su inicial: así se identifican categorías y
/// cuentas en listas y selectores. El fondo es un tinte del color; el icono se
/// oscurece (o aclara) para leerse sobre él.
class TintedDot extends StatelessWidget {
  const TintedDot({
    super.key,
    required this.color,
    this.icon,
    this.initial,
    this.size = 40,
  });
  final Color color;
  final IconData? icon;

  /// Letra que se muestra cuando no hay icono.
  final String? initial;
  final double size;

  /// Fondo del círculo sobre la superficie.
  static Color tint(Color base) => base.withValues(alpha: .18);

  /// El cuadro redondeado de lado [size] con el tinte de [base].
  static BoxDecoration box(Color base, double size) => BoxDecoration(
    color: tint(base),
    borderRadius: BorderRadius.circular(size * .36),
  );

  /// Color de una categoría para barras y porciones de gráfica: el propio en
  /// claro y algo aclarado en oscuro, para que se lea sobre el fondo oscuro.
  static Color accent(Color base, Brightness brightness) => brightness ==
          Brightness.dark
      ? Color.lerp(base, Colors.white, .28)!
      : base;

  /// Color del icono o de la letra sobre el tinte.
  static Color glyph(Color base, Brightness brightness) => Color.lerp(
    base,
    brightness == Brightness.dark ? Colors.white : Colors.black,
    .3,
  )!;

  @override
  Widget build(BuildContext context) {
    final strong = glyph(color, Theme.of(context).brightness);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: box(color, size),
      // Decorativo: la etiqueta accesible es el nombre de quien lo lleva.
      child: ExcludeSemantics(
        child: icon != null
            ? Icon(icon, size: size * .52, color: strong)
            : Text(
                (initial ?? '?').isEmpty ? '?' : initial!,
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
