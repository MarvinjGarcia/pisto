import { computed, onUnmounted, ref, shallowRef } from 'vue'
import type { Account } from '../../../lib/accounts'
import { ApiError } from '../../../lib/api'
import { apiDate } from '../../../lib/format'
import {
  getStatistics,
  totalsFor,
  type CurrencyTotals,
  type Granularity,
  type SeriesPoint,
  type Statistics,
} from '../../../lib/statistics'
import {
  barsEndFor,
  barsGranularity,
  comparisonFor,
  currentPeriod,
  granularityFor,
  isStep,
  periodEnd,
  periodLabel,
  periodsEndingAt,
  periodStart,
  rangeOf,
  sameRange,
  type StatsComparison,
  type StatsPeriod,
  type StatsRange,
  type StepSpan,
} from '../../../lib/statsPeriods'

/** Lo que se está viendo. Va junto para que nunca se mezclen cifras de un período con el nombre de otro. */
export interface StatsView {
  period: StatsPeriod
  accountId: string
  now: Date
  range: StatsRange
  comparison: StatsComparison
  report: Statistics
  /** El anterior a la misma altura y entero. `undefined` mientras llega; `null` si no se pudo. */
  before: Statistics | null | undefined
  whole: Statistics | null | undefined
}
interface BarsReport {
  accountId: string
  span: StepSpan
  range: StatsRange
  report: Statistics
}
type Choice = Pick<StatsView, 'period' | 'accountId'> & { currency: string }

const samePeriod = (a: StatsPeriod, b: StatsPeriod) =>
  a.span === b.span &&
  a.start?.getTime() === b.start?.getTime() &&
  (a.custom && b.custom ? sameRange(a.custom, b.custom) : a.custom === b.custom)

/**
 * Los datos de Estadísticas: el período elegido, con qué se compara y las barras de los últimos. Lo que
 * ya se ve no se quita hasta que llegue lo nuevo; si falla, la elección vuelve a lo que se está viendo.
 */
export function useStatistics(
  workspace: () => { id: string; base_currency: string } | undefined,
  accounts: () => Account[],
  initial: Partial<Choice> = {},
) {
  const abort = new AbortController()
  onUnmounted(() => abort.abort())

  const choice = ref<Choice>({
    period: initial.period ?? currentPeriod('month'),
    accountId: initial.accountId ?? '',
    currency: initial.currency ?? '',
  })
  const view = shallowRef<StatsView | null>(null)
  const loading = ref(false)
  /** No hay nada que enseñar. */
  const error = ref('')
  /** Se sigue viendo lo anterior: qué no se pudo cargar y cómo volver a pedirlo. */
  const notice = ref<{ text: string; retry: () => void } | null>(null)
  const today = ref(new Date())
  let request = 0

  const ask = (accountId: string, { from, to }: StatsRange, granularity: Granularity) =>
    getStatistics(
      workspace()!.id,
      {
        from: apiDate(from),
        to: apiDate(to),
        granularity,
        accountId: accountId || undefined,
      },
      abort.signal,
    )

  /** `silent`: en segundo plano, tras guardar algo; si falla no se dice. */
  async function load({ silent = false } = {}) {
    if (!workspace()) return
    const id = ++request
    const { period, accountId } = choice.value
    const now = new Date()
    today.value = now
    const range = rangeOf(period, now)
    const comparison = comparisonFor(period, now)
    loading.value = !silent
    error.value = ''
    notice.value = null

    // La comparación llega por su cuenta: si tarda o falla, las cifras no la esperan.
    const { toDate, whole } = comparison
    const wholeWork = ask(accountId, whole, granularityFor(whole))
    const beforeWork = sameRange(toDate, whole) ? wholeWork : ask(accountId, toDate, 'month')
    const compared = Promise.all([beforeWork, wholeWork]).catch(() => [null, null] as const)

    try {
      const report = await ask(accountId, range, granularityFor(range))
      if (id !== request) return
      const shown = view.value
      const same = shown && samePeriod(shown.period, period) && shown.accountId === accountId
      const kept = same ? shown : null
      view.value = {
        period,
        accountId,
        now,
        range,
        comparison,
        report,
        before: kept?.before,
        whole: kept?.whole,
      }
      void compared.then(([before, whole]) => {
        if (id !== request || !view.value) return
        view.value = {
          ...view.value,
          before: before ?? kept?.before ?? null,
          whole: whole ?? kept?.whole ?? null,
        }
      })
    } catch (cause) {
      if (abort.signal.aborted || id !== request) return
      fail(cause, silent, now)
    } finally {
      if (id === request) loading.value = false
    }
  }

  function fail(cause: unknown, silent: boolean, now: Date) {
    const shown = view.value
    const denied = cause instanceof ApiError && (cause.status === 401 || cause.status === 403)
    const own = denied ? cause.message : ''
    if (!shown) {
      error.value = own || 'No pudimos cargar las estadísticas.'
      return
    }
    const asked = { ...choice.value }
    const moved = !samePeriod(asked.period, shown.period)
    if (!moved && asked.accountId === shown.accountId) {
      if (!silent || denied)
        notice.value = {
          text: own || 'No pudimos actualizar las cifras.',
          retry: () => void refresh(),
        }
      return
    }
    // Vuelve a decir lo que se está viendo.
    choice.value = { period: shown.period, accountId: shown.accountId, currency: asked.currency }
    settleBars()
    notice.value = {
      text:
        own ||
        (moved
          ? `No pudimos cargar «${periodLabel(asked.period, now)}».`
          : 'No pudimos cargar esa cuenta.'),
      retry: () => choose(asked),
    }
  }

  // ------------------------------------------------------------------ las barras
  /** En qué período terminan. Cada tamaño (semana, mes, año) empieza de nuevo. */
  const bars = shallowRef<{ span: StepSpan; end: Date } | null>(null)
  const barReports = shallowRef<BarsReport[]>([])
  const barsError = ref(false)
  let barsRequest = 0

  const span = computed(() => (isStep(choice.value.period.span) ? choice.value.period.span : null))
  const current = computed(() => (span.value ? periodStart(span.value, today.value) : null))
  const selected = computed(() => choice.value.period.start ?? current.value)
  const starts = computed(() =>
    span.value && bars.value ? periodsEndingAt(span.value, bars.value.end) : [],
  )
  const covers = (loaded: BarsReport, start: Date) =>
    loaded.span === span.value &&
    loaded.accountId === choice.value.accountId &&
    loaded.range.from <= start &&
    loaded.range.to >= start
  /** Los tramos ya cargados de cada barra; `null` si esa todavía no. */
  const barPoints = computed(() =>
    starts.value.map(
      (start): SeriesPoint[] | null =>
        barReports.value
          .find((loaded) => covers(loaded, start))
          ?.report.series.filter(
            (point) => periodStart(span.value!, point.period).getTime() === start.getTime(),
          ) ?? null,
    ),
  )

  function settleBars() {
    const last = bars.value
    if (!span.value || !selected.value || !current.value) return
    const end = last?.span === span.value ? last.end : null
    bars.value = {
      span: span.value,
      end: barsEndFor(span.value, selected.value, current.value, end),
    }
  }
  async function loadBars(fresh = false) {
    if (!workspace() || !span.value || !starts.value.length) return
    const id = ++barsRequest
    barsError.value = false
    if (!fresh && barPoints.value.every(Boolean)) return
    const { accountId } = choice.value
    const asked = span.value
    const end = periodEnd(asked, starts.value[starts.value.length - 1]!)
    const range = {
      from: starts.value[0]!,
      to: end > today.value ? rangeOf(currentPeriod(asked), today.value).to : end,
    }
    try {
      const report = await ask(accountId, range, barsGranularity(asked))
      if (id !== barsRequest) return
      const entry = { accountId, span: asked, range, report }
      barReports.value = fresh ? [entry] : [entry, ...barReports.value]
    } catch {
      if (!abort.signal.aborted && id === barsRequest) barsError.value = true
    }
  }

  // ------------------------------------------------------------------ elegir
  function choose(changes: Partial<Choice>) {
    choice.value = { ...choice.value, ...changes }
    // Una cuenta solo tiene su moneda: la que se eligió antes dejaría la pantalla vacía.
    if (changes.accountId) {
      const account = accounts().find((a) => a.id === changes.accountId)
      if (account && account.currency !== choice.value.currency) choice.value.currency = ''
    }
    if (!('period' in changes) && !('accountId' in changes)) return
    today.value = new Date()
    settleBars()
    void loadBars()
    void load()
  }
  /** Una barra o una flecha. La del período en curso sigue siendo «este mes» cuando cambie el mes. */
  function step(start: Date) {
    if (!span.value) return
    const running = start.getTime() === current.value?.getTime()
    if (start.getTime() === selected.value?.getTime()) return
    choose({ period: { span: span.value, start: running ? null : start, custom: null } })
  }
  async function refresh({ silent = false } = {}) {
    today.value = new Date()
    settleBars()
    await Promise.all([load({ silent }), loadBars(true)])
  }

  // ------------------------------------------------------------------ la moneda
  const barsReport = computed(
    () =>
      barReports.value.find((loaded) => starts.value.some((start) => covers(loaded, start)))
        ?.report,
  )
  const sources = computed(() =>
    [view.value?.report, barsReport.value].flatMap((report) =>
      report?.totals.length ? [report] : [],
    ),
  )
  const currencies = computed(() => [
    ...new Set(sources.value.flatMap((report) => report.totals.map((t) => t.currency))),
  ])
  const currency = computed(() => {
    if (choice.value.currency) return choice.value.currency
    const base = workspace()?.base_currency ?? ''
    const totals = sources.value[0]?.totals
    if (totals)
      return totals.some((t) => t.currency === base)
        ? base
        : totals.reduce((most, t) => (t.count > most.count ? t : most)).currency
    return accounts().find((a) => a.id === choice.value.accountId)?.currency ?? base
  })
  const totals = computed(() =>
    view.value ? totalsFor(view.value.report, currency.value) : undefined,
  )
  /** Lo de la misma altura del anterior; `undefined` mientras llega, `null` si no hubo nada. */
  const totalsBefore = computed((): CurrencyTotals | null | undefined =>
    view.value?.before
      ? (totalsFor(view.value.before, currency.value) ?? null)
      : view.value?.before === null
        ? null
        : undefined,
  )

  return {
    choice,
    view,
    loading,
    error,
    notice,
    today,
    span,
    current,
    selected,
    starts,
    barPoints,
    barsError,
    currencies,
    currency,
    totals,
    totalsBefore,
    choose,
    step,
    refresh,
    loadBars,
    ask,
  }
}
