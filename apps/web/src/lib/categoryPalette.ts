// Colores de categoría con nombre, para elegirlos sin escribir hexadecimales. Son los mismos de la
// app móvil (`category_palette.dart`). El rojo oscuro se distingue del rojo semántico de errores y
// saldos negativos; no hay amarillo porque está reservado a la acción.
export interface PaletteColor {
  hex: string
  name: string
}

export const categoryPalette: readonly PaletteColor[] = [
  { hex: '#d9622b', name: 'Naranja' },
  { hex: '#b34747', name: 'Rojo oscuro' },
  { hex: '#8a5a32', name: 'Café' },
  { hex: '#8a6a1f', name: 'Ocre' },
  { hex: '#6c8e23', name: 'Lima' },
  { hex: '#5b7f3a', name: 'Oliva' },
  { hex: '#1d7a50', name: 'Verde' },
  { hex: '#2b7c86', name: 'Turquesa' },
  { hex: '#3c7a7a', name: 'Verde azulado' },
  { hex: '#2f6fb3', name: 'Azul' },
  { hex: '#4b6b8a', name: 'Acero' },
  { hex: '#6366f1', name: 'Índigo' },
  { hex: '#8a5a9b', name: 'Violeta' },
  { hex: '#a9507f', name: 'Magenta' },
  { hex: '#c2456b', name: 'Rosa' },
  { hex: '#5b6e86', name: 'Pizarra' },
  { hex: '#6b6b6b', name: 'Gris' },
]

/** Color de una categoría nueva. */
export const defaultCategoryColor = '#6366f1'

/** El nombre del color si pertenece a la paleta; si no, el propio hexadecimal. */
export function paletteName(hex: string | null | undefined): string {
  const value = hex?.toLowerCase()
  return categoryPalette.find((color) => color.hex === value)?.name ?? hex ?? 'Sin color'
}

export const isHexColor = (value: string | null | undefined): value is string =>
  !!value && /^#[0-9a-f]{6}$/i.test(value)
