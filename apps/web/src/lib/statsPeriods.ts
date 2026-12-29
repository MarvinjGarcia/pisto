// Los períodos de Estadísticas y con qué se compara cada uno: las mismas reglas que la app móvil
// (`statistics_period.dart` y `pace.dart`).
import { capitalized } from './dateRanges'
import { formatDay, startOfDay } from './format'
import type { Granularity, SeriesPoint } from './statistics'

/**
 * Lo que abarca un período. Semana, mes y año se recorren con las barras de arriba; los demás se
 * eligen en el filtro de fechas.
 */
export type StepSpan = 'week' | 'month' | 'year'
export type StatsSpan = StepSpan | 'days30' | 'days90' | 'custom'

/** Rango de fechas civiles locales, ambas incluidas. */
export interface StatsRange {
  from: Date
  to: Date
}
/** Sin `start` es el que está en curso: al cambiar de mes, «este mes» es el nuevo. */
export interface StatsPeriod {
  span: StatsSpan
  start: Date | null
  custom: StatsRange | null
}
export const currentPeriod = (span: StatsSpan): StatsPeriod => ({ span, start: null, custom: null })
export const customPeriod = (custom: StatsRange): StatsPeriod => ({
  span: 'custom',
  start: null,
  custom,
})

export const isStep = (span: StatsSpan): span is StepSpan =>
  span === 'week' || span === 'month' || span === 'year'
/** Cuántas barras se ven a la vez. */
export const barsOf = (span: StepSpan) => (span === 'year' ? 4 : 6)
/** El tramo con que se piden las barras. */
export const barsGranularity = (span: StepSpan): Granularity => (span === 'week' ? 'week' : 'month')

const utc = (day: Date) => Date.UTC(day.getFullYear(), day.getMonth(), day.getDate())
/** Días de un rango, contando los dos extremos. En UTC, para que un cambio de hora no quite ninguno. */
export const rangeDays = ({ from, to }: StatsRange) => Math.round((utc(to) - utc(from)) / 864e5) + 1
export const sameRange = (a: StatsRange, b: StatsRange) =>
  utc(a.from) === utc(b.from) && utc(a.to) === utc(b.to)

/**
 * Hasta un año se pide día a día, para dibujar cómo se fue acumulando. Más allá solo hacen falta los
 * totales (el servidor no da más de 400 tramos).
 */
export const granularityFor = (range: StatsRange): Granularity =>
  rangeDays(range) <= 366 ? 'day' : 'month'

/** Primer día de la semana (lunes), el mes o el año de `day`. */
export function periodStart(span: StepSpan, day: Date): Date {
  const [year, month] = [day.getFullYear(), day.getMonth()]
  if (span === 'week') return new Date(year, month, day.getDate() - ((day.getDay() + 6) % 7))
  return span === 'month' ? new Date(year, month, 1) : new Date(year, 0, 1)
}
/** El período que empieza `by` períodos después del que empieza en `start`. */
export function stepPeriod(span: StepSpan, start: Date, by: number): Date {
  const [year, month] = [start.getFullYear(), start.getMonth()]
  if (span === 'week') return new Date(year, month, start.getDate() + 7 * by)
  return span === 'month' ? new Date(year, month + by, 1) : new Date(year + by, 0, 1)
}
/** Último día del período que empieza en `start`. */
export function periodEnd(span: StepSpan, start: Date): Date {
  const next = stepPeriod(span, start, 1)
  return new Date(next.getFullYear(), next.getMonth(), next.getDate() - 1)
}

/** Los días que cubre un período: hasta hoy si está en curso. */
export function rangeOf(period: StatsPeriod, now: Date = new Date()): StatsRange {
  const today = startOfDay(now)
  const { span } = period
  if (span === 'custom') return period.custom!
  if (!isStep(span)) {
    const days = span === 'days30' ? 30 : 90
    return {
      from: new Date(today.getFullYear(), today.getMonth(), today.getDate() - (days - 1)),
      to: today,
    }
  }
  const start = period.start ?? periodStart(span, today)
  const end = periodEnd(span, start)
  return { from: start, to: today >= start && today < end ? today : end }
}

/** Con qué se compara un período. */
export interface StatsComparison {
  /** El anterior hasta la misma altura (del 1 al 28 de noviembre si hoy es 28 de diciembre)… */
  toDate: StatsRange
  /** …y entero. */
  whole: StatsRange
  /** Lo que sigue a «L 1,920 menos que…»: «al 28 de noviembre», «en octubre». */
  phrase: string
  /** Cómo se llama en la gráfica: «noviembre». */
  name: string
  /** Días que ocupa la gráfica: los del más largo de los dos períodos enteros. */
  length: number
}

/** «noviembre», o «noviembre 2025» si no es de este año. */
function monthYear(date: Date, now: Date): string {
  const month = new Intl.DateTimeFormat('es', { month: 'long' }).format(date)
  return date.getFullYear() === now.getFullYear() ? month : `${month} ${date.getFullYear()}`
}

/**
 * El período anterior y por dónde iba a estas alturas. Semanas, meses y años se comparan con los
 * mismos días del anterior; los demás rangos, con los días de justo antes.
 */
export function comparisonFor(period: StatsPeriod, now: Date = new Date()): StatsComparison {
  const range = rangeOf(period, now)
  const { span } = period
  if (!isStep(span)) {
    const days = rangeDays(range)
    const [y, m, d] = [range.from.getFullYear(), range.from.getMonth(), range.from.getDate()]
    const before = { from: new Date(y, m, d - days), to: new Date(y, m, d - 1) }
    const name = days === 1 ? 'el día anterior' : `los ${days} días anteriores`
    return {
      toDate: before,
      whole: before,
      phrase: days === 1 ? name : `en ${name}`,
      name,
      length: days,
    }
  }
  const start = stepPeriod(span, range.from, -1)
  const whole = { from: start, to: periodEnd(span, start) }
  const full = periodEnd(span, range.from)
  const reached = range.to
  let cut: Date
  // El último día de febrero ya es el mes entero: se compara con enero entero.
  if (utc(reached) === utc(full)) cut = whole.to
  else if (span === 'week')
    cut = new Date(start.getFullYear(), start.getMonth(), start.getDate() + rangeDays(range) - 1)
  else {
    // El mismo día; si ese mes no lo tiene (30 de marzo), su último.
    const month = span === 'month' ? start.getMonth() : reached.getMonth()
    const last = new Date(start.getFullYear(), month + 1, 0).getDate()
    cut = new Date(start.getFullYear(), month, Math.min(reached.getDate(), last))
  }
  const entire = utc(cut) === utc(whole.to)
  const month = monthYear(start, now)
  const year = cut.getFullYear()
  const onDay = `al ${cut.getDate()} de ${monthYear(cut, cut)}${year === now.getFullYear() ? '' : ` de ${year}`}`
  const running = !period.start || utc(reached) === utc(now)
  const week = running ? 'la semana pasada' : 'la semana anterior'
  return {
    toDate: { from: start, to: cut },
    whole,
    phrase:
      span === 'week'
        ? entire
          ? week
          : `${week} a estas alturas`
        : entire
          ? `en ${span === 'month' ? month : start.getFullYear()}`
          : onDay,
    name: span === 'week' ? week : span === 'month' ? month : String(start.getFullYear()),
    length: Math.max(rangeDays({ from: range.from, to: full }), rangeDays(whole)),
  }
}

/** Los `count` períodos que terminan en el que empieza en `end`, del más antiguo al más reciente. */
export const periodsEndingAt = (span: StepSpan, end: Date, count = barsOf(span)) =>
  Array.from({ length: count }, (_, i) => stepPeriod(span, end, i - count + 1))

/**
 * En qué período terminan las barras para que se vea `start`. Mientras quepa en las que hay (`end`)
 * no se mueven; si no, queda con períodos a ambos lados.
 */
export function barsEndFor(span: StepSpan, start: Date, current: Date, end: Date | null): Date {
  const capped = (value: Date) => (value > current ? current : value)
  const first = stepPeriod(span, end ?? current, 1 - barsOf(span))
  if (start < first) return capped(stepPeriod(span, start, 1))
  if (!end) return current
  return start > end ? capped(stepPeriod(span, start, barsOf(span) - 2)) : end
}

/** «11 sep – 10 oct»; un solo día se escribe una vez. */
export const periodRangeText = ({ from, to }: StatsRange, now: Date = new Date()) =>
  utc(from) === utc(to) ? formatDay(from, now) : `${formatDay(from, now)} – ${formatDay(to, now)}`

/** «22–28 dic», o «28 dic – 3 ene» si cruza de mes. El año solo sale si la semana no empieza en este. */
function weekText(from: Date, now: Date): string {
  const to = periodEnd('week', from)
  const end = formatDay(to, from.getFullYear() === now.getFullYear() ? to : now)
  return from.getMonth() === to.getMonth()
    ? `${from.getDate()}–${end}`
    : `${formatDay(from, from)} – ${end}`
}

/** El nombre de un período: «Diciembre», «Noviembre 2025», «22–28 dic», «2026», «30 días»… */
export function periodLabel(period: StatsPeriod, now: Date = new Date()): string {
  const range = rangeOf(period, now)
  if (period.span === 'custom') return periodRangeText(range, now)
  if (!isStep(period.span)) return period.span === 'days30' ? '30 días' : '90 días'
  return capitalized(stepText(period.span, range.from, now))
}
function stepText(span: StepSpan, start: Date, now: Date): string {
  if (span === 'week') return weekText(start, now)
  return span === 'year' ? String(start.getFullYear()) : monthYear(start, now)
}

/** Lo que va bajo una barra: «22 dic» (el lunes), «dic» o «2026». */
export function barLabel(span: StepSpan, start: Date): string {
  if (span === 'week') return formatDay(start, start)
  if (span === 'year') return String(start.getFullYear())
  return new Intl.DateTimeFormat('es', { month: 'short' }).format(start).replace('.', '')
}
/** La misma barra, dicha entera. */
export const barCaption = (span: StepSpan, start: Date, now: Date = new Date()) =>
  `${span === 'week' ? 'semana ' : ''}${stepText(span, start, now)}`

/** Los extremos de la gráfica de un período. */
export function axisEnds(period: StatsPeriod, length: number, now: Date = new Date()) {
  if (period.span === 'week') return ['lun', 'dom'] as const
  if (period.span === 'month') return ['1', String(length)] as const
  if (period.span === 'year') return ['ene', 'dic'] as const
  const range = rangeOf(period, now)
  return [formatDay(range.from, now), formatDay(range.to, now)] as const
}

/**
 * Lo acumulado día a día en un rango: el elemento `i` es lo que se llevaba al terminar el día `i + 1`.
 * Los días sin movimientos suman cero, los mande la API o no.
 */
export function accumulatedByDay(
  points: SeriesPoint[],
  range: StatsRange,
  value: (point: SeriesPoint) => bigint,
): bigint[] {
  const perDay = Array<bigint>(rangeDays(range)).fill(0n)
  for (const point of points) {
    const day = rangeDays({ from: range.from, to: point.period }) - 1
    if (day >= 0 && day < perDay.length) perDay[day]! += value(point)
  }
  let running = 0n
  return perDay.map((amount) => (running += amount))
}

/** Junta los tramos de una serie en los períodos que empiezan en `starts`; los que no traen nada, en cero. */
export function amountsByPeriod(
  span: StepSpan,
  starts: Date[],
  points: SeriesPoint[],
  value: (point: SeriesPoint) => bigint,
): bigint[] {
  const sums = new Map<number, bigint>()
  for (const point of points) {
    const key = utc(periodStart(span, point.period))
    sums.set(key, (sums.get(key) ?? 0n) + value(point))
  }
  return starts.map((start) => sums.get(utc(start)) ?? 0n)
}
