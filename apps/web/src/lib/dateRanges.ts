// Los rangos de fechas que se piden casi siempre y cómo se nombran, igual que en la app móvil
// (`movement_filters.dart`). Las fechas van como `YYYY-MM-DD` local, el valor de `<input type="date">`.
import { apiDate, formatDay, formatRange, parseApiDay, startOfDay } from './format'

export interface QuickRange {
  label: string
  from: string
  to: string
}

export const capitalized = (text: string) => (text ? text[0]!.toUpperCase() + text.slice(1) : text)

/** «diciembre»; con el año si no es el actual («octubre de 2025»). */
export function monthName(date: Date, now: Date = new Date()): string {
  return new Intl.DateTimeFormat('es', {
    month: 'long',
    year: date.getFullYear() === now.getFullYear() ? undefined : 'numeric',
  }).format(date)
}

export function quickRanges(now: Date = new Date()): QuickRange[] {
  const today = startOfDay(now)
  const at = (month: number, day: number) => apiDate(new Date(today.getFullYear(), month, day))
  const m = today.getMonth()
  const d = today.getDate()
  const to = apiDate(today)
  return [
    { label: 'Hoy', from: to, to },
    { label: 'Esta semana', from: at(m, d - ((today.getDay() + 6) % 7)), to },
    { label: 'Este mes', from: at(m, 1), to },
    { label: 'Mes anterior', from: at(m - 1, 1), to: at(m, 0) },
    { label: '30 días', from: at(m, d - 29), to },
  ]
}

/** Por su atajo («Este mes»), por el mes si es uno completo («Octubre») o por sus fechas. */
export function rangeLabel(from: string, to: string, now: Date = new Date()): string {
  if (!from && !to) return 'Fecha'
  if (!from) return `Hasta ${formatDay(parseApiDay(to), now)}`
  if (!to) return `Desde ${formatDay(parseApiDay(from), now)}`
  const quick = quickRanges(now).find((range) => range.from === from && range.to === to)
  if (quick) return quick.label
  const start = parseApiDay(from)
  const end = parseApiDay(to)
  const whole =
    start.getDate() === 1 &&
    end.getTime() === new Date(start.getFullYear(), start.getMonth() + 1, 0).getTime()
  return whole ? capitalized(monthName(start, now)) : formatRange(start, end, now)
}
