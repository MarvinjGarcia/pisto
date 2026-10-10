import { describe, expect, it } from 'vitest'
import {
  apiDate,
  dayLabel,
  formatDateTime,
  formatDay,
  formatRange,
  formatWeekday,
  parseApiDay,
} from '../lib/format'

const now = new Date(2026, 9, 10, 15) // sáb 10 oct 2026

describe('dates in Spanish, as in the mobile app', () => {
  it('drops the year only for the current one', () => {
    expect(formatDay(new Date(2026, 9, 9), now)).toBe('9 oct')
    expect(formatDay(new Date(2025, 9, 9), now)).toBe('9 oct 2025')
  })
  it('writes the weekday without commas or dots', () => {
    expect(formatWeekday(new Date(2026, 9, 9), now)).toBe('vie 9 oct')
    expect(formatWeekday(new Date(2025, 9, 5), now)).toBe('dom 5 oct 2025')
  })
  it('labels today, yesterday and older days', () => {
    expect(dayLabel(new Date(2026, 9, 10), now)).toBe('Hoy · sáb 10 oct')
    expect(dayLabel(new Date(2026, 9, 9, 23, 59), now)).toBe('Ayer · vie 9 oct')
    expect(dayLabel(new Date(2026, 9, 7), now)).toBe('mié 7 oct')
  })
  it('knows yesterday across month and year boundaries', () => {
    const newYear = new Date(2027, 0, 1, 9)
    expect(dayLabel(new Date(2026, 11, 31), newYear)).toBe('Ayer · jue 31 dic 2026')
  })
  it('writes date and time without seconds', () => {
    expect(formatDateTime(new Date(2026, 9, 9, 17, 0))).toBe('9 oct 2026, 5:00 p. m.')
  })
  it('writes a range', () => {
    expect(formatRange(new Date(2026, 9, 1), new Date(2026, 9, 10), now)).toBe('1 oct – 10 oct')
  })
  it('reads API days as local dates, without a time-zone shift', () => {
    const day = parseApiDay('2026-10-01')
    expect([day.getFullYear(), day.getMonth(), day.getDate()]).toEqual([2026, 9, 1])
    expect(apiDate(day)).toBe('2026-10-01')
  })
})
