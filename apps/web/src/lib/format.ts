// Formatos de fecha en español, los mismos que usa la app móvil (`lib/core/format.dart`).
// Todo es solo para mostrar: las fechas viajan a la API en ISO 8601 con zona horaria.
const locale = 'es'

/** «oct.» → «oct»: la web usa la forma corta sin punto, como el móvil. */
const tidy = (text: string) => text.replace(/\./g, '').replace(/,/g, '').replace(/\s+/g, ' ').trim()

const startOfDay = (date: Date) => new Date(date.getFullYear(), date.getMonth(), date.getDate())

const short = (date: Date, withWeekday: boolean, withYear: boolean) =>
  tidy(
    new Intl.DateTimeFormat(locale, {
      weekday: withWeekday ? 'short' : undefined,
      day: 'numeric',
      month: 'short',
      year: withYear ? 'numeric' : undefined,
    }).format(date),
  )

/** «9 oct 2026»; sin el año cuando es el año en curso («9 oct»). */
export function formatDay(date: Date, now: Date = new Date()): string {
  return short(date, false, date.getFullYear() !== now.getFullYear())
}

/** «vie 9 oct»; con el año si no es el actual («lun 5 oct 2025»). */
export function formatWeekday(date: Date, now: Date = new Date()): string {
  return short(date, true, date.getFullYear() !== now.getFullYear())
}

/** «5:00 p. m.». */
export function formatTime(date: Date): string {
  return new Intl.DateTimeFormat(locale, { hour: 'numeric', minute: '2-digit', hour12: true })
    .format(date)
    .replace(/ | /g, ' ')
}

/** «9 oct 2026, 5:00 p. m.». */
export function formatDateTime(date: Date): string {
  const day = tidy(
    new Intl.DateTimeFormat(locale, { day: 'numeric', month: 'short', year: 'numeric' }).format(
      date,
    ),
  )
  return `${day}, ${formatTime(date)}`
}

/** «Hoy · vie 9 oct», «Ayer · jue 8 oct» o «mié 7 oct». */
export function dayLabel(day: Date, now: Date = new Date()): string {
  const today = startOfDay(now)
  const base = formatWeekday(day, today)
  const target = startOfDay(day).getTime()
  if (target === today.getTime()) return `Hoy · ${base}`
  const yesterday = new Date(today.getFullYear(), today.getMonth(), today.getDate() - 1)
  if (target === yesterday.getTime()) return `Ayer · ${base}`
  return base
}

/** «1 oct – 10 oct»; el año se muestra cuando alguno de los dos extremos no es el actual. */
export function formatRange(from: Date, to: Date, now: Date = new Date()): string {
  return `${formatDay(from, now)} – ${formatDay(to, now)}`
}

/** `YYYY-MM-DD` de la API como fecha local (sin saltos por zona horaria). */
export function parseApiDay(value: string): Date {
  const [year, month, day] = value.split('-').map(Number)
  return new Date(year!, (month ?? 1) - 1, day ?? 1)
}

/** `YYYY-MM-DD` a partir de una fecha local, el formato de los filtros de la API. */
export function apiDate(date: Date): string {
  const pad = (part: number) => String(part).padStart(2, '0')
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`
}

export { startOfDay }
