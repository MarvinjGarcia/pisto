import { describe, expect, it } from 'vitest'
import { fraction } from '../composables/useCountUp'
import { chartRatio, formatPercent, formatShare, wholePercents } from '../lib/chartMath'
import { apiDate } from '../lib/format'
import {
  accumulatedByDay,
  amountsByPeriod,
  axisEnds,
  barCaption,
  barLabel,
  barsEndFor,
  comparisonFor,
  currentPeriod,
  customPeriod,
  granularityFor,
  periodLabel,
  periodsEndingAt,
  rangeDays,
  rangeOf,
  type StatsPeriod,
  type StatsRange,
  type StepSpan,
} from '../lib/statsPeriods'
import {
  balanceOf,
  categoriesFor,
  lastBalance,
  parseBalanceSeries,
  parseStatistics,
  seriesFor,
  totalsFor,
} from '../lib/statistics'

describe('chart math, exact where it shows money', () => {
  it('computes percentages with integers, to one decimal', () => {
    expect(formatPercent(1n, 3n)).toBe('33.3 %')
    expect(formatPercent(2n, 3n)).toBe('66.7 %')
    expect(formatPercent(1n, 0n)).toBe('0.0 %')
    expect(formatPercent(900719925474099n, 9007199254740991n)).toBe('10.0 %')
  })
  it('shares whole percentages that always add up to 100', () => {
    expect(wholePercents([1n, 1n, 1n])).toEqual([34, 33, 33])
    expect(wholePercents([995n, 4n, 1n])).toEqual([100, 0, 0])
    expect(wholePercents([0n, 0n])).toEqual([0, 0])
    expect(formatShare(39, 100n)).toBe('39 %')
    expect(formatShare(0, 1n)).toBe('<1 %')
    expect(formatShare(0, 0n)).toBe('0 %')
  })
  it('scales bars without floating point on the amounts', () => {
    expect(chartRatio(50n, 100n)).toBe(0.5)
    expect(chartRatio(-5n, 100n)).toBe(0)
    expect(chartRatio(500n, 100n)).toBe(1)
    expect(chartRatio(5n, 0n)).toBe(0)
  })
  it('counts up through exact fractions that end on the value', () => {
    const big = 9007199254740993123n
    expect(fraction(big, 0)).toBe(0n)
    expect(fraction(big, 1)).toBe(big)
    expect(fraction(big, 0.5)).toBe((big * 500n) / 1000n)
    expect(fraction(-250000n, 0.5)).toBe(-125000n)
  })
})

const days = ({ from, to }: StatsRange) => `${apiDate(from)} ${apiDate(to)}`
const from = (span: StepSpan, ...start: [number, number, number]): StatsPeriod => ({
  span,
  start: new Date(...start),
  custom: null,
})

describe('periods', () => {
  // Un martes.
  const now = new Date(2026, 11, 29, 20)

  it('covers up to today while it runs, and whole once finished', () => {
    expect(days(rangeOf(currentPeriod('week'), now))).toBe('2026-12-28 2026-12-29')
    expect(days(rangeOf(currentPeriod('month'), now))).toBe('2026-12-01 2026-12-29')
    expect(days(rangeOf(currentPeriod('year'), now))).toBe('2026-01-01 2026-12-29')
    expect(days(rangeOf(currentPeriod('days30'), now))).toBe('2026-11-30 2026-12-29')
    expect(days(rangeOf(from('month', 2026, 1, 1), now))).toBe('2026-02-01 2026-02-28')
    // El domingo todavía es de la semana que empezó el lunes.
    expect(days(rangeOf(currentPeriod('week'), new Date(2027, 0, 3)))).toBe('2026-12-28 2027-01-03')
  })

  it('asks day by day up to a year, for the pace, and by month beyond', () => {
    expect(granularityFor(rangeOf(currentPeriod('year'), now))).toBe('day')
    const long = { from: new Date(2024, 0, 1), to: now }
    expect(granularityFor(rangeOf(customPeriod(long), now))).toBe('month')
  })

  it('names each period and its bars', () => {
    expect(periodLabel(currentPeriod('month'), now)).toBe('Diciembre')
    expect(periodLabel(from('month', 2025, 10, 1), now)).toBe('Noviembre 2025')
    expect(periodLabel(from('week', 2026, 11, 21), now)).toBe('21–27 dic')
    expect(periodLabel(currentPeriod('week'), now)).toBe('28 dic – 3 ene')
    expect(periodLabel(currentPeriod('year'), now)).toBe('2026')
    expect(periodLabel(currentPeriod('days90'), now)).toBe('90 días')
    const one = customPeriod({ from: new Date(2026, 9, 9), to: new Date(2026, 9, 9) })
    expect(periodLabel(one, now)).toBe('9 oct')
    expect(barLabel('month', new Date(2026, 11, 1))).toBe('dic')
    expect(barLabel('week', new Date(2026, 11, 21))).toBe('21 dic')
    expect(barCaption('week', new Date(2026, 11, 21), now)).toBe('semana 21–27 dic')
    expect(axisEnds(currentPeriod('month'), 31, now)).toEqual(['1', '31'])
  })

  it('keeps the bars still while the chosen period fits in them', () => {
    const month = (year: number, index: number) => new Date(year, index, 1)
    const december = month(2026, 11)
    const end = (start: Date, last: Date | null) =>
      apiDate(barsEndFor('month', start, december, last))
    expect(end(month(2026, 6), null)).toBe('2026-12-01')
    expect(end(month(2026, 6), december)).toBe('2026-12-01')
    // Más atrás de lo que se ve: queda con uno a su derecha.
    expect(end(month(2026, 5), december)).toBe('2026-07-01')
    expect(end(month(2026, 7), month(2026, 6))).toBe('2026-12-01')
    expect(periodsEndingAt('month', december).map(apiDate)[0]).toBe('2026-07-01')
    expect(periodsEndingAt('year', month(2026, 0))).toHaveLength(4)
  })
})

describe('con qué se compara cada período', () => {
  const compared = (period: StatsPeriod, now: Date) => {
    const { toDate, phrase } = comparisonFor(period, now)
    return `${days(toDate)} · ${phrase}`
  }

  it('compares a month in progress with the same days of the previous one', () => {
    expect(compared(currentPeriod('month'), new Date(2026, 11, 29, 20))).toBe(
      '2026-11-01 2026-11-29 · al 29 de noviembre',
    )
    expect(compared(currentPeriod('month'), new Date(2027, 0, 5))).toBe(
      '2026-12-01 2026-12-05 · al 5 de diciembre de 2026',
    )
  })
  it('shortens to the last day when the previous month does not have it', () => {
    expect(compared(currentPeriod('month'), new Date(2027, 2, 30))).toBe(
      '2027-02-01 2027-02-28 · en febrero',
    )
  })
  it('compares a finished month with the whole previous one', () => {
    expect(compared(from('month', 2026, 10, 1), new Date(2026, 11, 29))).toBe(
      '2026-10-01 2026-10-31 · en octubre',
    )
    // El último día del mes ya es el mes entero, aunque febrero sea más corto que enero.
    expect(compared(currentPeriod('month'), new Date(2027, 1, 28))).toBe(
      '2027-01-01 2027-01-31 · en enero',
    )
  })
  it('compares weeks and years with the same point of the previous one', () => {
    const now = new Date(2026, 11, 29)
    expect(compared(currentPeriod('week'), now)).toBe(
      '2026-12-21 2026-12-22 · la semana pasada a estas alturas',
    )
    expect(compared(from('week', 2026, 11, 14), now)).toBe(
      '2026-12-07 2026-12-13 · la semana anterior',
    )
    expect(compared(currentPeriod('year'), now)).toBe(
      '2025-01-01 2025-12-29 · al 29 de diciembre de 2025',
    )
    expect(compared(currentPeriod('year'), new Date(2028, 1, 29))).toBe(
      '2027-01-01 2027-02-28 · al 28 de febrero de 2027',
    )
  })
  it('compares any other range with the days right before it', () => {
    const { toDate, phrase, length } = comparisonFor(currentPeriod('days30'), new Date(2026, 9, 10))
    expect([days(toDate), phrase, length]).toEqual([
      '2026-08-12 2026-09-10',
      'en los 30 días anteriores',
      30,
    ])
    const one = { from: new Date(2026, 9, 10), to: new Date(2026, 9, 10) }
    expect(compared(customPeriod(one), new Date(2026, 9, 10))).toBe(
      '2026-10-09 2026-10-09 · el día anterior',
    )
  })
  it('gives the chart the length of the longest of the two', () => {
    expect(comparisonFor(currentPeriod('month'), new Date(2027, 1, 3)).length).toBe(31)
    expect(comparisonFor(currentPeriod('week'), new Date(2027, 1, 3)).length).toBe(7)
  })
})

describe('what is drawn', () => {
  const point = (day: Date, expense: bigint) => ({
    period: day,
    currency: 'HNL',
    income: 0n,
    expense,
    net: -expense,
  })
  it('accumulates day by day, with the days the server skips', () => {
    const range = { from: new Date(2026, 11, 1), to: new Date(2026, 11, 5) }
    const points = [point(new Date(2026, 11, 2), 100n), point(new Date(2026, 11, 4), 50n)]
    expect(accumulatedByDay(points, range, (p) => p.expense)).toEqual([0n, 100n, 100n, 150n, 150n])
    expect(rangeDays(range)).toBe(5)
  })
  it('gathers what each bar adds up to', () => {
    const starts = [new Date(2026, 10, 1), new Date(2026, 11, 1)]
    const points = [point(new Date(2026, 11, 7), 30n), point(new Date(2026, 11, 14), 12n)]
    expect(amountsByPeriod('month', starts, points, (p) => p.expense)).toEqual([0n, 42n])
  })
})

describe('reading the API', () => {
  const report = {
    timezone: 'America/Tegucigalpa',
    from: '2026-10-01',
    to: '2026-10-10',
    granularity: 'day',
    totals: [
      { currency: 'HNL', income: '2800000', expense: '9007199254740991', net: '1', count: 3 },
    ],
    series: [{ period: '2026-10-01', currency: 'HNL', income: '100', expense: '40', net: '60' }],
    categories: [
      { currency: 'HNL', kind: 'expense', id: 'b', name: 'Beta', amount: '10', count: 1 },
      { currency: 'HNL', kind: 'expense', id: 'a', name: 'Alfa', amount: '10', count: 1 },
      { currency: 'HNL', kind: 'expense', id: 'c', name: 'Gamma', amount: '90', count: 2 },
      { currency: 'USD', kind: 'expense', id: 'd', name: 'Otra', amount: '5', count: 1 },
    ],
    previous: { from: '2026-09-21', to: '2026-09-30', totals: [], categories: [] },
  }
  it('keeps amounts as exact bigints, beyond 2^53', () => {
    const stats = parseStatistics(report)
    expect(totalsFor(stats, 'HNL')?.expense).toBe(9007199254740991n)
    expect(seriesFor(stats, 'HNL')[0]!.period.getDate()).toBe(1)
    expect(stats.previous?.from).toBe('2026-09-21')
  })
  it('sorts categories by amount, then name, within one currency and kind', () => {
    const stats = parseStatistics(report)
    expect(categoriesFor(stats, 'HNL', 'expense').map((c) => c.name)).toEqual([
      'Gamma',
      'Alfa',
      'Beta',
    ])
  })
  it('still reads an API that only sends monthly series', () => {
    const { series: _series, ...old } = report
    const stats = parseStatistics({
      ...old,
      granularity: undefined,
      monthly: [{ month: '2026-10', currency: 'HNL', income: '1', expense: '2', net: '-1' }],
    })
    expect(stats.granularity).toBe('month')
    expect(stats.series[0]!.period.getMonth()).toBe(9)
  })
  it('reads the balance series and its last value', () => {
    const series = parseBalanceSeries({
      series: [
        {
          currency: 'HNL',
          start: '100',
          points: [
            { period: '2026-10-01', end: '2026-10-01', balance: '150' },
            { period: '2026-10-02', end: '2026-10-02', balance: '120' },
          ],
        },
        { currency: 'USD', start: '7', points: [] },
      ],
    })
    expect(lastBalance(balanceOf(series, 'HNL')!)).toBe(120n)
    expect(lastBalance(balanceOf(series, 'USD')!)).toBe(7n)
    expect(balanceOf(series, 'EUR')).toBeUndefined()
  })
})
