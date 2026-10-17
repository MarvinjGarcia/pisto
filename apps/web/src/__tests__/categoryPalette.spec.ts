import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'
import {
  categoryPalette,
  defaultCategoryColor,
  isHexColor,
  paletteName,
} from '../lib/categoryPalette'

describe('category palette', () => {
  it('is the same palette as the mobile app, so a colour looks the same everywhere', () => {
    // Las pruebas se ejecutan desde apps/web.
    const source = readFileSync(
      resolve(process.cwd(), '../mobile/lib/features/categories/category_palette.dart'),
      'utf8',
    )
    const mobile = [...source.matchAll(/PaletteColor\('(#[0-9a-f]{6})', '([^']+)'\)/g)].map(
      (match) => ({ hex: match[1], name: match[2] }),
    )
    expect(mobile).toHaveLength(17)
    expect([...categoryPalette]).toEqual(mobile)
  })
  it('has unique, well-formed colours, and the default belongs to the palette', () => {
    expect(new Set(categoryPalette.map((c) => c.hex)).size).toBe(categoryPalette.length)
    for (const color of categoryPalette) expect(isHexColor(color.hex)).toBe(true)
    expect(categoryPalette.some((c) => c.hex === defaultCategoryColor)).toBe(true)
  })
  it('names a palette colour, ignoring case, and falls back to the hex', () => {
    expect(paletteName('#2F6FB3')).toBe('Azul')
    expect(paletteName('#B34747')).toBe('Rojo oscuro')
    expect(paletteName('#123456')).toBe('#123456')
    expect(paletteName(null)).toBe('Sin color')
    expect(isHexColor('url(x)')).toBe(false)
  })
})
