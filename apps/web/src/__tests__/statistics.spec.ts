import { describe, expect, it } from 'vitest'
import { fraction } from '../composables/useCountUp'
import {
  chartRatio,
  compactAmount,
  formatPercent,
  formatVariation,
  niceAxis,
  variationPercent,
} from '../lib/chartMath'
import {
  axisLabel,
  granularityFor,
  periodCaption,
  periodRangeText,
  rangeDays,
  rangeFor,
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
  it('abbreviates axis labels like the mobile app', () => {
    expect([950, 1500, 12000, 1200000, -2500].map(compactAmount)).toEqual([
      '950',
      '1.5 mil',
      '12 mil',
      '1.2 M',
      '−2.5 mil',
    ])
  })
  it('computes percentages with integers, to one decimal', () => {
    expect(formatPercent(1n, 3n)).toBe('33.3 %')
    expect(formatPercent(2n, 3n)).toBe('66.7 %')
    expect(formatPercent(1n, 0n)).toBe('0.0 %')
    expect(formatPercent(900719925474099n, 9007199254740991n)).toBe('10.0 %')
  })
  it('measures variation against a non-zero base only', () => {
    expect(variationPercent(125n, 100n)).toBe(25)
    expect(variationPercent(50n, 100n)).toBe(-50)
    expect(variationPercent(100n, 0n)).toBeNull()
    expect(variationPercent(1n, 3n)).toBe(-66.7)
    expect(formatVariation(-12.34)).toBe('12.3 %')
  })
  it('chooses a round axis that covers the maximum', () => {
    expect(niceAxis(0)).toEqual({ interval: 1, top: 1 })
    const axis = niceAxis(7300)
    expect(axis.top).toBeGreaterThan(7300)
    expect(axis.top % axis.interval).toBe(0)
    expect([1, 2, 5].includes(axis.interval / 10 ** Math.floor(Math.log10(axis.interval)))).toBe(
      true,
    )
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

describe('periods', () => {
  const now = new Date(2026, 9, 10, 15)
  it('builds the quick ranges, both ends included', () => {
    const days30 = rangeFor('days30', now)
    expect([days30.from.getMonth(), days30.from.getDate()]).toEqual([8, 11])
    expect(rangeDays(days30)).toBe(30)
    const last = rangeFor('lastMonth', now)
    expect([last.from.getMonth(), last.from.getDate(), last.to.getDate()]).toEqual([8, 1, 30])
    expect(rangeFor('thisYear', now).from.getMonth()).toBe(0)
    expect(rangeDays(rangeFor('days7', now))).toBe(7)
  })
  it('uses a coarser bucket as the range grows, never more than ~31 bars', () => {
    expect(granularityFor(rangeFor('days30', now))).toBe('day')
    expect(granularityFor(rangeFor('days90', now))).toBe('week')
    expect(granularityFor(rangeFor('thisYear', now))).toBe('month')
  })
  it('labels the axis and the reading of a bucket', () => {
    const day = new Date(2026, 9, 9)
    expect(axisLabel(day, 'day')).toBe('9')
    expect(axisLabel(day, 'month')).toBe('oct')
    expect(periodCaption(day, 'day', now)).toBe('vie 9 oct')
    expect(periodCaption(day, 'week', now)).toBe('Semana del 9 oct')
    expect(periodCaption(day, 'month', now)).toBe('Octubre')
    expect(periodRangeText(day, day, now)).toBe('9 oct')
    expect(periodRangeText(new Date(2026, 8, 11), day, now)).toBe('11 sept – 9 oct')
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
