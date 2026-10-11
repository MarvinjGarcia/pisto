import { describe, expect, it } from 'vitest'
import { currencyOptions, filterOptions, timezoneOptions } from '../lib/pickerOptions'

describe('time zones', () => {
  const zones = timezoneOptions()
  it('lists the IANA zones with the city, the region and the offset', () => {
    const option = zones.find((z) => z.value === 'America/Tegucigalpa')!
    expect(option.label).toBe('Tegucigalpa')
    expect(option.detail).toBe('América · UTC−06:00')
    expect(option.display).toBe('Tegucigalpa (UTC−06:00)')
    expect(zones.some((z) => z.value === 'UTC')).toBe(true)
    expect(zones.length).toBeGreaterThan(100)
  })
  it('keeps the person current zone even if the browser does not list it', () => {
    const list = timezoneOptions('Mars/Olympus')
    expect(list[0]).toMatchObject({ value: 'Mars/Olympus', display: 'Mars/Olympus' })
    expect(list).toHaveLength(zones.length + 1)
  })
  it('searches by city, id or the Spanish name of the zone, ignoring accents and case', () => {
    expect(filterOptions(zones, 'TEGUCIGALPA').map((z) => z.value)).toContain('America/Tegucigalpa')
    expect(filterOptions(zones, 'america mexico').map((z) => z.value)).toContain(
      'America/Mexico_City',
    )
    expect(filterOptions(zones, 'madrid').map((z) => z.value)).toContain('Europe/Madrid')
    expect(filterOptions(zones, 'zzzz')).toEqual([])
  })
})

describe('currencies', () => {
  const currencies = currencyOptions()
  it('puts the lempira, the dollar and the euro first, with their Spanish names', () => {
    expect(currencies.slice(0, 3).map((c) => c.value)).toEqual(['HNL', 'USD', 'EUR'])
    expect(currencies[0]!.detail.toLowerCase()).toContain('lempira')
    expect(currencies[0]!.display).toMatch(/^HNL · /)
  })
  it('searches by code or by name, ignoring accents', () => {
    expect(filterOptions(currencies, 'dolar').map((c) => c.value)).toContain('USD')
    expect(filterOptions(currencies, 'gtq').map((c) => c.value)).toContain('GTQ')
    expect(filterOptions(currencies, '  ')).toBe(currencies)
  })
  it('keeps a code the list does not know', () => {
    expect(currencyOptions('XYZ')[0]!.value).toBe('XYZ')
  })
})
