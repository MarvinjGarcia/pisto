import { describe, expect, it } from 'vitest'
import { cardPalette } from '../lib/accountStyle'
import { spaceColor, suggestSpaceIcon } from '../lib/spaceStyle'

describe('color e icono de un espacio', () => {
  it('suggests the icon from the name, like the app', () => {
    expect(suggestSpaceIcon('Viaje a Roatán')).toBe('plane')
    expect(suggestSpaceIcon('Mi negocio')).toBe('briefcase-business')
    expect(suggestSpaceIcon('CASA de playa')).toBe('house')
    expect(suggestSpaceIcon('Pareja')).toBe('users')
    expect(suggestSpaceIcon('Personal')).toBe('wallet')
    expect(suggestSpaceIcon('Varios')).toBeUndefined()
  })
  it('gives the first ones clearly different colors, and starts over after the last', () => {
    const first = Array.from({ length: 8 }, (_, index) => spaceColor(index))
    expect(new Set(first).size).toBe(8)
    expect(first.slice(0, 3)).toEqual([0, 2, 4].map((index) => cardPalette[index]!.hex))
    expect(spaceColor(8)).toBe(first[0])
  })
})
