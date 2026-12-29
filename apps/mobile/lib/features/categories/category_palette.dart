/// Un color de categoría con nombre, para elegirlo sin escribir hexadecimales.
class PaletteColor {
  const PaletteColor(this.hex, this.name);
  final String hex, name;
}

/// Colores de categoría. El rojo oscuro se mantiene visualmente separado del
/// rojo semántico de errores y saldos negativos. No incluye amarillo, reservado
/// a la acción. Un test comprueba el contraste en claro y oscuro.
const categoryPalette = <PaletteColor>[
  PaletteColor('#d9622b', 'Naranja'),
  PaletteColor('#b34747', 'Rojo oscuro'),
  PaletteColor('#8a5a32', 'Café'),
  PaletteColor('#8a6a1f', 'Ocre'),
  PaletteColor('#6c8e23', 'Lima'),
  PaletteColor('#5b7f3a', 'Oliva'),
  PaletteColor('#1d7a50', 'Verde'),
  PaletteColor('#2b7c86', 'Turquesa'),
  PaletteColor('#3c7a7a', 'Verde azulado'),
  PaletteColor('#2f6fb3', 'Azul'),
  PaletteColor('#4b6b8a', 'Acero'),
  PaletteColor('#6366f1', 'Índigo'),
  PaletteColor('#8a5a9b', 'Violeta'),
  PaletteColor('#a9507f', 'Magenta'),
  PaletteColor('#c2456b', 'Rosa'),
  PaletteColor('#5b6e86', 'Pizarra'),
  PaletteColor('#6b6b6b', 'Gris'),
];

/// Color por omisión de una categoría nueva.
const defaultCategoryColor = '#6366f1';

/// El nombre del color si pertenece a la paleta. Uno de fuera (las categorías con
/// que empieza un espacio, por ejemplo) es «Actual»: su código no le dice nada a
/// nadie.
String paletteName(String? hex) {
  final value = hex?.toLowerCase();
  for (final color in categoryPalette) {
    if (color.hex == value) return color.name;
  }
  return hex == null ? 'Sin color' : 'Actual';
}
