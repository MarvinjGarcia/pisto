import { formatDay, formatWeekday } from './format'
import type { Granularity } from './statistics'

/** Periodos rápidos de Estadísticas (los mismos de la app móvil). */
export type StatsPeriod =
  'days7' | 'days30' | 'thisMonth' | 'lastMonth' | 'days90' | 'thisYear' | 'custom'

export const periodNames: Record<StatsPeriod, string> = {
  days7: '7 días',
  days30: '30 días',
  thisMonth: 'Este mes',
  lastMonth: 'Mes anterior',
  days90: '90 días',
  thisYear: 'Este año',
  custom: 'Otro…',
}
export const periodOrder = Object.keys(periodNames) as StatsPeriod[]

/** Rango de fechas civiles locales, ambas incluidas. */
export interface StatsRange {
  from: Date
  to: Date
}

export function rangeDays(range: StatsRange): number {
  const a = Date.UTC(range.from.getFullYear(), range.from.getMonth(), range.from.getDate())
  const b = Date.UTC(range.to.getFullYear(), range.to.getMonth(), range.to.getDate())
  return Math.round((b - a) / 86400000) + 1
}

/** Tramo de las barras: diario hasta un mes, semanal hasta ~4 meses y mensual después. */
export function granularityFor(range: StatsRange): Granularity {
  const days = rangeDays(range)
  return days <= 31 ? 'day' : days <= 120 ? 'week' : 'month'
}

export function rangeFor(
  period: StatsPeriod,
  now: Date = new Date(),
  custom?: StatsRange,
): StatsRange {
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate())
  const back = (days: number) =>
    new Date(today.getFullYear(), today.getMonth(), today.getDate() - days)
  switch (period) {
    case 'days7':
      return { from: back(6), to: today }
    case 'days30':
      return { from: back(29), to: today }
    case 'days90':
      return { from: back(89), to: today }
    case 'thisMonth':
      return { from: new Date(today.getFullYear(), today.getMonth()), to: today }
    case 'lastMonth':
      return {
        from: new Date(today.getFullYear(), today.getMonth() - 1),
        to: new Date(today.getFullYear(), today.getMonth(), 0),
      }
    case 'thisYear':
      return { from: new Date(today.getFullYear(), 0, 1), to: today }
    case 'custom':
      return custom ?? { from: new Date(today.getFullYear(), today.getMonth()), to: today }
  }
}

/** «11 sep – 10 oct»; un solo día se escribe una vez. */
export function periodRangeText(from: Date, to: Date, now: Date = new Date()): string {
  return from.getTime() === to.getTime()
    ? formatDay(from, now)
    : `${formatDay(from, now)} – ${formatDay(to, now)}`
}

/** Rótulo del eje X de un tramo que empieza en [start]. */
export function axisLabel(start: Date, granularity: Granularity): string {
  if (granularity === 'day') return String(start.getDate())
  if (granularity === 'week') return formatDay(start, start)
  return new Intl.DateTimeFormat('es', { month: 'short' }).format(start).replace('.', '')
}

/** Texto completo de un tramo para la lectura bajo la gráfica. */
export function periodCaption(
  start: Date,
  granularity: Granularity,
  now: Date = new Date(),
): string {
  if (granularity === 'day') return formatWeekday(start, now)
  if (granularity === 'week') return `Semana del ${formatDay(start, now)}`
  const text = new Intl.DateTimeFormat('es', {
    month: 'long',
    year: start.getFullYear() === now.getFullYear() ? undefined : 'numeric',
  }).format(start)
  return text.charAt(0).toUpperCase() + text.slice(1)
}
