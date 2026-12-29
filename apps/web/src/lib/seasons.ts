import { seasons, type PistoSeason } from '../assets/themes.generated'

// Qué temporada toca según la fecha. Es la misma cuenta que hace la app
// (apps/mobile/lib/core/theme/season_calendar.dart).

/** El Domingo de Resurrección del año (calendario gregoriano, algoritmo de Meeus/Jones/Butcher). */
export function easterSunday(year: number): Date {
  const div = (a: number, b: number) => Math.floor(a / b)
  const a = year % 19
  const b = div(year, 100)
  const c = year % 100
  const d = div(b, 4)
  const e = b % 4
  const f = div(b + 8, 25)
  const g = div(b - f + 1, 3)
  const h = (19 * a + b - d - g + 15) % 30
  const i = div(c, 4)
  const k = c % 4
  const l = (32 + 2 * e + 2 * i - h - k) % 7
  const m = div(a + 11 * h + 22 * l, 451)
  const n = h + l - 7 * m + 114
  return new Date(year, div(n, 31) - 1, (n % 31) + 1)
}

/** ¿Está activa ese día? Las fechas fijas pueden cruzar el año. Cuenta el día completo. */
export function seasonIsActive(season: PistoSeason, now: Date): boolean {
  const day = new Date(now.getFullYear(), now.getMonth(), now.getDate())
  if (season.easter) {
    const easter = easterSunday(day.getFullYear())
    const at = (days: number) =>
      new Date(easter.getFullYear(), easter.getMonth(), easter.getDate() + days)
    return day >= at(-season.easter.before) && day <= at(season.easter.after)
  }
  const key = (day.getMonth() + 1) * 100 + day.getDate()
  const from = season.from[0] * 100 + season.from[1]
  const to = season.to[0] * 100 + season.to[1]
  return from <= to ? key >= from && key <= to : key >= from || key <= to
}

/** La temporada de ese día, si hay. Si dos coincidieran, manda la primera de la lista. */
export const activeSeason = (now: Date): PistoSeason | undefined =>
  seasons.find((season) => seasonIsActive(season, now))

/** El último día de la temporada, estando activa ese día. */
export function seasonEnds(season: PistoSeason, now: Date): Date {
  if (season.easter) {
    const easter = easterSunday(now.getFullYear())
    return new Date(easter.getFullYear(), easter.getMonth(), easter.getDate() + season.easter.after)
  }
  const [month, day] = season.to
  const end = new Date(now.getFullYear(), month - 1, day)
  // Navidad termina el año que viene.
  return end < new Date(now.getFullYear(), now.getMonth(), now.getDate())
    ? new Date(now.getFullYear() + 1, month - 1, day)
    : end
}

/** «6 de enero». */
export const dayAndMonth = (date: Date) =>
  new Intl.DateTimeFormat('es', { day: 'numeric', month: 'long' }).format(date)
