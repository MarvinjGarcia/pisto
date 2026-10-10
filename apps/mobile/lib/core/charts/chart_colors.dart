import 'package:flutter/material.dart';

import '../theme/tokens.g.dart';

/// Colores de las gráficas por categoría. Salen de `design/tokens.json`, donde
/// el orden (naranja, azul, aguamarina, violeta, magenta) se validó con el
/// script de la guía de visualización: separación para daltónicos ≥ 16 en claro y
/// oscuro, sin amarillo (reservado a la acción), verde (ingresos) ni rojo (saldos
/// negativos). Aguamarina y magenta quedan bajo 3:1 sobre claro, así que cada
/// porción siempre lleva su nombre e importe visibles en la lista.
class ChartColors {
  const ChartColors._();

  /// Cuántas categorías propias se pintan; el resto se agrupa en «Otras».
  static const slots = 5;

  /// Color de la porción número [rank] (0 = la mayor).
  static Color slice(int rank, Brightness brightness) {
    final palette = brightness == Brightness.dark
        ? PistoTokens.chartDark
        : PistoTokens.chartLight;
    return palette[rank % palette.length];
  }

  /// «Otras»: gris neutro, a propósito sin identidad de color.
  static Color other(Brightness brightness) => brightness == Brightness.dark
      ? PistoTokens.chartOtherDark
      : PistoTokens.chartOtherLight;
}
