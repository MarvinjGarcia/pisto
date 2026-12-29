import { apiRequest } from './api'
import { parseApiDay } from './format'

// Tipos y llamadas de las estadísticas. Los importes viajan como cadenas de unidades menores
// y se mantienen en `bigint`; solo las coordenadas de dibujo pasan a `number`.
export type Granularity = 'day' | 'week' | 'month'

export interface CurrencyTotals {
  currency: string
  income: bigint
  expense: bigint
  net: bigint
  count: number
}
export interface SeriesPoint {
  period: Date
  currency: string
  income: bigint
  expense: bigint
  net: bigint
}
export interface CategoryTotal {
  currency: string
  kind: string
  id: string | null
  name: string
  amount: bigint
  count: number
}
export interface PreviousPeriod {
  from: string
  to: string
  totals: CurrencyTotals[]
  categories: CategoryTotal[]
}
export interface Statistics {
  timezone: string
  from: string
  to: string
  granularity: Granularity
  totals: CurrencyTotals[]
  series: SeriesPoint[]
  categories: CategoryTotal[]
  previous: PreviousPeriod | null
}
/** Lo que suman los movimientos con una misma nota («Netflix»). */
export interface NoteTotal {
  note: string
  amount: bigint
  count: number
}
/** En qué se fue una categoría, nota por nota. */
export interface CategoryNotes {
  items: NoteTotal[]
  /** Los que no tienen nota, los que no caben en `items` y todos juntos. */
  unnamed: Omit<NoteTotal, 'note'>
  rest: Omit<NoteTotal, 'note'>
  total: Omit<NoteTotal, 'note'>
}
export interface BalancePoint {
  period: Date
  end: Date
  balance: bigint
}
export interface CurrencyBalance {
  currency: string
  start: bigint
  points: BalancePoint[]
}
export interface BalanceSeries {
  series: CurrencyBalance[]
}

type Raw = Record<string, unknown>
const big = (value: unknown) => BigInt(String(value))
const totals = (rows: Raw[]): CurrencyTotals[] =>
  rows.map((row) => ({
    currency: String(row.currency),
    income: big(row.income),
    expense: big(row.expense),
    net: big(row.net),
    count: Number(row.count),
  }))
const categories = (rows: Raw[]): CategoryTotal[] =>
  rows.map((row) => ({
    currency: String(row.currency),
    kind: String(row.kind),
    id: (row.id as string | null) ?? null,
    name: String(row.name),
    amount: big(row.amount),
    count: Number(row.count),
  }))

/** Convierte la respuesta de la API; una API anterior a las series solo enviaba `monthly`. */
export function parseStatistics(data: Raw): Statistics {
  const rawSeries = ((data.series ?? data.monthly) as Raw[]) ?? []
  const previous = data.previous as Raw | null | undefined
  return {
    timezone: String(data.timezone),
    from: String(data.from),
    to: String(data.to),
    granularity: (data.granularity as Granularity | undefined) ?? 'month',
    totals: totals(data.totals as Raw[]),
    series: rawSeries.map((row) => ({
      period: parseApiDay(String(row.period ?? `${String(row.month)}-01`)),
      currency: String(row.currency),
      income: big(row.income),
      expense: big(row.expense),
      net: big(row.net),
    })),
    categories: categories(data.categories as Raw[]),
    previous: previous
      ? {
          from: String(previous.from),
          to: String(previous.to),
          totals: totals(previous.totals as Raw[]),
          categories: categories(previous.categories as Raw[]),
        }
      : null,
  }
}

export function parseBalanceSeries(data: Raw): BalanceSeries {
  return {
    series: (data.series as Raw[]).map((row) => ({
      currency: String(row.currency),
      start: big(row.start),
      points: (row.points as Raw[]).map((point) => ({
        period: parseApiDay(String(point.period)),
        end: parseApiDay(String(point.end)),
        balance: big(point.balance),
      })),
    })),
  }
}

export const totalsFor = (statistics: { totals: CurrencyTotals[] }, currency: string) =>
  statistics.totals.find((row) => row.currency === currency)
export const seriesFor = (statistics: Statistics, currency: string) =>
  statistics.series.filter((point) => point.currency === currency)
/** Categorías de una moneda y tipo, de mayor a menor importe. */
export function categoriesFor(
  source: { categories: CategoryTotal[] },
  currency: string,
  kind: string,
): CategoryTotal[] {
  return source.categories
    .filter((row) => row.currency === currency && row.kind === kind)
    .sort((a, b) =>
      a.amount === b.amount ? a.name.localeCompare(b.name, 'es') : a.amount < b.amount ? 1 : -1,
    )
}
export const balanceOf = (series: BalanceSeries, currency: string) =>
  series.series.find((row) => row.currency === currency)
export const lastBalance = (balance: CurrencyBalance) =>
  balance.points.length ? balance.points[balance.points.length - 1]!.balance : balance.start

export interface StatisticsFilters {
  from: string
  to: string
  accountId?: string
  currency?: string
  granularity?: Granularity
  compare?: 'previous'
}
const query = (filters: object) => {
  const params = new URLSearchParams()
  for (const [key, value] of Object.entries(filters)) if (value) params.set(key, value)
  return params.toString()
}
export async function getStatistics(
  workspaceId: string,
  filters: StatisticsFilters,
  signal?: AbortSignal,
): Promise<Statistics> {
  return parseStatistics(
    await apiRequest<Raw>(
      `/workspaces/${encodeURIComponent(workspaceId)}/statistics?${query(filters)}`,
      { signal },
    ),
  )
}
export interface CategoryNotesFilters {
  from: string
  to: string
  kind: string
  categoryId: string
  currency: string
  accountId?: string
}
export async function getCategoryNotes(
  workspaceId: string,
  filters: CategoryNotesFilters,
  signal?: AbortSignal,
): Promise<CategoryNotes> {
  const data = await apiRequest<Raw>(
    `/workspaces/${encodeURIComponent(workspaceId)}/statistics/category-notes?${query(filters)}`,
    { signal },
  )
  const sum = (row: unknown) => {
    const { amount, count } = row as Raw
    return { amount: big(amount), count: Number(count) }
  }
  return {
    items: (data.items as Raw[]).map((row) => ({ note: String(row.note ?? ''), ...sum(row) })),
    unnamed: sum(data.unnamed),
    rest: sum(data.rest),
    total: sum(data.total),
  }
}
export async function getBalanceSeries(
  workspaceId: string,
  filters: Omit<StatisticsFilters, 'compare'>,
  signal?: AbortSignal,
): Promise<BalanceSeries> {
  return parseBalanceSeries(
    await apiRequest<Raw>(
      `/workspaces/${encodeURIComponent(workspaceId)}/balance-series?${query(filters)}`,
      { signal },
    ),
  )
}
