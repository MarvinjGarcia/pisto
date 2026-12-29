import { describe, expect, it } from 'vitest'
import { seasons } from '../assets/themes.generated'
import { seasonLayers } from '../assets/brandSeasons.generated'
import { activeSeason, dayAndMonth, easterSunday, seasonEnds } from '../lib/seasons'

// Los mismos casos que apps/mobile/test: la web y la app deben cambiar el mismo día.
const on = (year: number, month: number, day: number, hour = 12) =>
  activeSeason(new Date(year, month - 1, day, hour))?.id
const ends = (year: number, month: number, day: number) => {
  const now = new Date(year, month - 1, day)
  return dayAndMonth(seasonEnds(activeSeason(now)!, now))
}

describe('temporadas por fecha', () => {
  it('knows Easter Sunday', () => {
    const at = (year: number) => easterSunday(year).toDateString()
    expect(at(2024)).toBe(new Date(2024, 2, 31).toDateString())
    expect(at(2025)).toBe(new Date(2025, 3, 20).toDateString())
    expect(at(2026)).toBe(new Date(2026, 3, 5).toDateString())
    expect(at(2027)).toBe(new Date(2027, 2, 28).toDateString())
    expect(at(2038)).toBe(new Date(2038, 3, 25).toDateString())
  })

  it('covers whole days, and Navidad crosses the year', () => {
    expect(on(2026, 11, 30, 23)).toBeUndefined()
    expect(on(2026, 12, 1, 0)).toBe('navidad')
    expect(on(2027, 1, 6, 23)).toBe('navidad')
    expect(on(2027, 1, 7, 0)).toBeUndefined()
    expect(ends(2026, 12, 29)).toBe('6 de enero')
    expect(
      seasonEnds(activeSeason(new Date(2026, 11, 29))!, new Date(2026, 11, 29)).getFullYear(),
    ).toBe(2027)
  })

  it('has September and the weeks around Easter', () => {
    expect(on(2026, 9, 1)).toBe('patrio')
    expect(on(2026, 9, 30, 23)).toBe('patrio')
    expect(on(2026, 10, 1)).toBeUndefined()
    expect(on(2026, 3, 21)).toBeUndefined()
    expect(on(2026, 3, 22)).toBe('verano')
    expect(on(2026, 4, 12)).toBe('verano')
    expect(on(2026, 4, 13)).toBeUndefined()
    expect(ends(2026, 4, 1)).toBe('12 de abril')
  })

  it('has an outfit for the logo in every season', () => {
    for (const season of seasons) expect(seasonLayers[season.id]?.length).toBeGreaterThan(0)
  })
})
