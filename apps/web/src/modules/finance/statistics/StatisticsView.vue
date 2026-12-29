<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useHideBalances } from '../../../composables/useHideBalances'
import { useMedia } from '../../../composables/useMedia'
import { listAccounts, type Account } from '../../../lib/accounts'
import { listCategories, type Category } from '../../../lib/categories'
import { capitalized } from '../../../lib/dateRanges'
import { apiDate, formatWeekday, parseApiDay } from '../../../lib/format'
import { formatAmount } from '../../../lib/money'
import {
  categoriesFor,
  seriesFor,
  totalsFor,
  type CategoryTotal,
  type CurrencyTotals,
} from '../../../lib/statistics'
import {
  accumulatedByDay,
  amountsByPeriod,
  axisEnds,
  barCaption,
  currentPeriod,
  customPeriod,
  granularityFor,
  isStep,
  periodLabel,
  periodRangeText,
  rangeDays,
  type StatsPeriod,
  type StatsSpan,
} from '../../../lib/statsPeriods'
import { useUiStore } from '../../../stores/ui'
import AccountMark from '../../../components/AccountMark.vue'
import FilterMenu, { type FilterOption } from '../../../components/movements/FilterMenu.vue'
import RangeDialog from '../../../components/movements/RangeDialog.vue'
import AccountRanking from '../../../components/statistics/AccountRanking.vue'
import CategoryNotesSheet from '../../../components/statistics/CategoryNotesSheet.vue'
import CategoryRanking from '../../../components/statistics/CategoryRanking.vue'
import FlowFigure from '../../../components/statistics/FlowFigure.vue'
import PaceChart from '../../../components/statistics/PaceChart.vue'
import PeriodBars from '../../../components/statistics/PeriodBars.vue'
import EmptyState from '../../../components/ui/EmptyState.vue'
import HideBalancesButton from '../../../components/ui/HideBalancesButton.vue'
import SegmentedControl from '../../../components/ui/SegmentedControl.vue'
import { useWorkspace } from '../workspace'
import { useAccountTotals } from './useAccountTotals'
import { useStatistics } from './useStatistics'

type Metric = 'expense' | 'income'

const workspace = useWorkspace()
const ui = useUiStore()
const route = useRoute()
const router = useRouter()
const { hidden } = useHideBalances()
const abort = new AbortController()
const accounts = ref<Account[]>([])
const categories = ref<Category[]>([])

// ------------------------------------------------------------------ la dirección
/** Lo elegido va en la dirección: volver desde Movimientos o recargar lo conserva. */
const text = (key: string) => {
  const value = route.query[key]
  return typeof value === 'string' ? value : ''
}
const day = (key: string) => (/^\d{4}-\d{2}-\d{2}$/.test(text(key)) ? parseApiDay(text(key)) : null)
function periodFromQuery(): StatsPeriod {
  const [from, to] = [day('from'), day('to')]
  if (from && to && from <= to) return customPeriod({ from, to })
  const span = text('span') as StatsSpan
  if (span === 'days30' || span === 'days90') return currentPeriod(span)
  return { span: isStep(span) ? span : 'month', start: day('start'), custom: null }
}
const stats = useStatistics(
  () => workspace.value ?? undefined,
  () => accounts.value,
  { period: periodFromQuery(), accountId: text('accountId'), currency: text('currency') },
)
const { choice, view, loading, error, notice, today, span, current, selected, starts } = stats
const { barPoints, barsError, currencies, currency, totals, totalsBefore } = stats
const metric = ref<Metric>(text('kind') === 'income' ? 'income' : 'expense')

watch([choice, metric], () => {
  const { period, accountId, currency } = choice.value
  const query = {
    span: period.custom || (period.span === 'month' && !period.start) ? '' : period.span,
    start: period.start ? apiDate(period.start) : '',
    from: period.custom ? apiDate(period.custom.from) : '',
    to: period.custom ? apiDate(period.custom.to) : '',
    accountId,
    currency,
    kind: metric.value === 'income' ? 'income' : '',
  }
  void router.replace({ query: Object.fromEntries(Object.entries(query).filter(([, v]) => v)) })
})

// ------------------------------------------------------------------ los filtros
const spans = [
  { value: 'week', label: 'Semana' },
  { value: 'month', label: 'Mes' },
  { value: 'year', label: 'Año' },
] as const
const setSpan = (value: string) => stats.choose({ period: currentPeriod(value as StatsSpan) })

const dates: FilterOption[] = [
  { value: 'days30', label: 'Últimos 30 días' },
  { value: 'days90', label: 'Últimos 90 días' },
  { value: 'custom', label: 'Otro rango…' },
]
const rangeOpen = ref(false)
const chosenDates = computed({
  get: () => (span.value ? '' : choice.value.period.span),
  set: (value) => {
    if (value === 'custom') rangeOpen.value = true
    else stats.choose({ period: currentPeriod((value || 'month') as StatsSpan) })
  },
})
const datesText = computed(() => {
  const { period } = choice.value
  if (span.value) return ''
  return period.custom
    ? periodRangeText(period.custom, today.value)
    : dates.find((d) => d.value === period.span)!.label
})
const applyRange = (range: { from: string; to: string }) =>
  stats.choose({
    period: customPeriod({ from: parseApiDay(range.from), to: parseApiDay(range.to) }),
  })

const accountOptions = computed<FilterOption[]>(() => [
  { value: '', label: 'Todas las cuentas' },
  ...[...accounts.value]
    .sort((a, b) => Number(!!a.archived_at) - Number(!!b.archived_at))
    .map((a) => ({
      value: a.id,
      label: a.name,
      group: a.archived_at ? 'Archivadas' : undefined,
    })),
])
const account = (id: string) => accounts.value.find((a) => a.id === id)

// ------------------------------------------------------------------ las cifras
const money = (value: bigint) => (hidden.value ? '••••' : formatAmount(value, currency.value))
const nouns = { expense: 'gastos', income: 'ingresos' }
const label = computed(() => (view.value ? periodLabel(view.value.period, view.value.now) : ''))
const days = computed(() => (view.value ? periodRangeText(view.value.range, view.value.now) : ''))
const phrase = computed(() => view.value?.comparison.phrase ?? '')

/** «L 1,920.00 menos que al 28 de noviembre». `null`: no hay nada que decir; `undefined`: aún no llega. */
function changeOf(of: Metric | 'net') {
  const now = totals.value
  if (!now || !view.value || totalsBefore.value === undefined) return undefined
  const then: CurrencyTotals | null = totalsBefore.value
  // No se pudo comparar: no se dice que no había nada.
  if (view.value.before === null) return null
  if (!then || (of !== 'net' && !then[of])) {
    if (!now[of]) return null
    const noun = of === 'net' ? 'movimientos' : nouns[of]
    return { rest: `Sin ${noun} ${phrase.value} para comparar` }
  }
  const diff = now[of] - then[of]
  if (!diff) return { rest: `Igual que ${phrase.value}` }
  return {
    amount: `${money(diff < 0n ? -diff : diff)} ${diff > 0n ? 'más' : 'menos'}`,
    rest: `que ${phrase.value}`,
    // Buena noticia: se gastó menos o entró más. Lo contrario no se pinta de rojo.
    good: diff > 0n !== (of === 'expense'),
  }
}
const change = computed(() => changeOf(metric.value))
const hint = (of: Metric | 'net') => {
  const { amount, rest } = changeOf(of) ?? {}
  return rest ? `${amount ? `${amount} ` : ''}${rest}` : ''
}

const pace = computed(() => {
  const shown = view.value
  const amount = totals.value?.[metric.value]
  if (!shown || !amount || granularityFor(shown.range) !== 'day' || shown.comparison.length < 2)
    return null
  const { report, range, whole, comparison, now, period } = shown
  const pick = (point: { income: bigint; expense: bigint }) => point[metric.value]
  const before =
    whole && totalsFor(whole, currency.value)?.[metric.value]
      ? accumulatedByDay(seriesFor(whole, currency.value), comparison.whole, pick)
      : null
  const own = isStep(period.span)
    ? barCaption(period.span, range.from, now)
    : periodLabel(period, now)
  return {
    current: accumulatedByDay(seriesFor(report, currency.value), range, pick),
    previous: before,
    length: comparison.length,
    ends: axisEnds(period, comparison.length, now),
    name: own,
    previousName: comparison.name,
    label: `${metric.value === 'expense' ? 'Gasto acumulado' : 'Ingresos acumulados'} día a día${
      before ? `, comparado con ${comparison.name}` : ''
    }`,
    /** «día 12» en un mes; en lo demás, su fecha en este período. */
    dayAt: (index: number) => {
      if (period.span === 'month') return `Día ${index + 1}`
      const at = new Date(range.from)
      at.setDate(at.getDate() + index)
      return formatWeekday(at, now)
    },
  }
})

const barAmounts = computed(() =>
  barPoints.value.map((points, i) =>
    points && span.value
      ? amountsByPeriod(
          span.value,
          [starts.value[i]!],
          points.filter((point) => point.currency === currency.value),
          (point) => point[metric.value],
        )[0]!
      : null,
  ),
)
const barsTitle = computed(
  () =>
    `${metric.value === 'expense' ? 'Gastos' : 'Ingresos'} por ${{ week: 'semana', month: 'mes', year: 'año' }[span.value ?? 'month']}`,
)
const table = ref(false)
const tableRows = computed(() =>
  starts.value.map((start, i) => {
    const mine = barPoints.value[i]?.filter((point) => point.currency === currency.value)
    const sum = (of: 'income' | 'expense' | 'net') =>
      mine ? money(mine.reduce((total, point) => total + point[of], 0n)) : '…'
    return {
      start,
      name: capitalized(barCaption(span.value!, start, today.value)),
      values: [sum('income'), sum('expense'), sum('net')],
    }
  }),
)

// ------------------------------------------------------------------ el reparto
const byAccount = ref(false)
const all = ref(false)
const wide = useMedia('(min-width: 1080px)')
const categoryById = computed(() => new Map(categories.value.map((c) => [c.id, c])))
const rows = computed(() =>
  view.value ? categoriesFor(view.value.report, currency.value, metric.value) : [],
)
const rowsBefore = computed(() => {
  const before = view.value?.before
  return before && totalsBefore.value?.[metric.value]
    ? categoriesFor(before, currency.value, metric.value)
    : null
})
const ownAccounts = computed(() => accounts.value.filter((a) => a.currency === currency.value))
const splits = computed(() => !view.value?.accountId && ownAccounts.value.length > 1)
const accountTotals = useAccountTotals((account) =>
  stats.ask(account.id, view.value!.range, 'month'),
)
const { totals: perAccount, failed: accountsFailed } = accountTotals
function loadAccounts(retry = false) {
  if (!byAccount.value || !splits.value || !view.value) return
  const { report } = view.value
  const key = [report.from, report.to, ...ownAccounts.value.map((a) => a.id)].join('|')
  void accountTotals.load(report, key, ownAccounts.value, retry)
}
watch([byAccount, () => view.value?.report, ownAccounts], () => loadAccounts())
watch([metric, () => choice.value.period], () => (all.value = false))

const opened = ref<CategoryTotal | null>(null)
const movementsOf = (filter: { categoryId: string } | { accountId: string }) => {
  if (!view.value) return
  const { accountId, range } = view.value
  void router.push({
    path: '/dashboard/transactions',
    query: {
      kind: metric.value,
      ...(accountId ? { accountId } : {}),
      ...filter,
      from: apiDate(range.from),
      to: apiDate(range.to),
    },
  })
}

async function loadLookups() {
  const ws = workspace.value?.id
  if (!ws) return
  // Sin ellas las cifras siguen: solo faltan los colores y los filtros.
  await Promise.all([
    listAccounts(ws, abort.signal, 'all').then((list) => (accounts.value = list)),
    listCategories(ws, abort.signal, 'all').then((list) => (categories.value = list)),
  ]).catch(() => undefined)
}
onMounted(() => {
  void loadLookups()
  void stats.refresh()
})
onUnmounted(() => abort.abort())
watch(
  () => ui.dataVersion,
  () => {
    void loadLookups()
    void stats.refresh({ silent: true })
  },
)
</script>

<template>
  <section class="page statistics">
    <header class="page-head">
      <h1>Estadísticas</h1>
      <HideBalancesButton />
    </header>

    <div class="stats-filters">
      <SegmentedControl
        name="stats-span"
        label="Período"
        :options="spans"
        :model-value="(span ?? '') as 'month'"
        @update:model-value="setSpan"
      />
      <div class="filter-track" role="group" aria-label="Filtros">
        <FilterMenu v-model="chosenDates" name="Fechas" :current="datesText" :options="dates" />
        <FilterMenu
          name="Cuenta"
          :model-value="choice.accountId"
          :current="choice.accountId ? (account(choice.accountId)?.name ?? 'Una cuenta') : ''"
          :options="accountOptions"
          @update:model-value="(accountId) => stats.choose({ accountId })"
        >
          <template #option="{ option }">
            <AccountMark v-if="option.value" :account="account(option.value)" />
          </template>
        </FilterMenu>
        <SegmentedControl
          v-if="currencies.length > 1"
          name="stats-currency"
          label="Moneda"
          :options="currencies.map((code) => ({ value: code, label: code }))"
          :model-value="currency"
          @update:model-value="(currency) => stats.choose({ currency })"
        />
      </div>
    </div>
    <RangeDialog
      v-model:open="rangeOpen"
      :from="choice.period.custom ? apiDate(choice.period.custom.from) : ''"
      :to="choice.period.custom ? apiDate(choice.period.custom.to) : ''"
      closed
      action="Ver estas fechas"
      @apply="applyRange"
    />

    <div v-if="notice" class="notice-error" role="alert">
      <p>{{ notice.text }}</p>
      <button type="button" class="btn btn-outline btn-small" @click="notice.retry()">
        Reintentar
      </button>
    </div>
    <div v-if="error" class="notice-error" role="alert">
      <p>{{ error }}</p>
      <button type="button" class="btn btn-outline btn-small" @click="stats.refresh()">
        Reintentar
      </button>
    </div>

    <div v-else class="stats-grid">
      <div class="stats-column">
        <section v-if="span && selected && current" class="card" aria-labelledby="bars-title">
          <div class="card-line">
            <h2 id="bars-title" class="card-label">{{ barsTitle }}</h2>
            <button
              type="button"
              class="link-button small"
              :aria-expanded="table"
              @click="table = !table"
            >
              {{ table ? 'Ver barras' : 'Ver como tabla' }}
            </button>
          </div>
          <div v-if="table" class="table-wrap">
            <table class="data-table tabular">
              <caption class="visually-hidden">
                Lo que entró, salió y quedó en cada período
              </caption>
              <thead>
                <tr>
                  <th scope="col">Período</th>
                  <th scope="col">Entró</th>
                  <th scope="col">Salió</th>
                  <th scope="col">Quedó</th>
                </tr>
              </thead>
              <tbody>
                <tr
                  v-for="row in tableRows"
                  :key="row.start.getTime()"
                  :class="{ 'is-current': row.start.getTime() === selected.getTime() }"
                >
                  <th scope="row">
                    <button type="button" class="link-button" @click="stats.step(row.start)">
                      {{ row.name }}
                    </button>
                  </th>
                  <td v-for="(value, i) in row.values" :key="i">{{ value }}</td>
                </tr>
              </tbody>
            </table>
          </div>
          <PeriodBars
            v-else
            :span="span"
            :starts="starts"
            :amounts="barAmounts"
            :selected="selected"
            :current="current"
            :now="today"
            :money="money"
            @select="stats.step"
          />
          <p v-if="barsError" class="bars-error muted small" role="alert">
            No pudimos cargar las barras.
            <button type="button" class="link-button small" @click="stats.loadBars()">
              Reintentar
            </button>
          </p>
        </section>

        <div
          v-if="!view"
          class="card skeleton-stack"
          role="status"
          aria-label="Cargando estadísticas"
        >
          <span class="skeleton" style="width: 140px; height: 18px" />
          <span class="skeleton" style="height: 46px" />
          <span class="skeleton" style="width: 60%; height: 14px" />
          <span class="skeleton" style="height: 170px" />
        </div>
        <section
          v-else-if="totals"
          class="card stats-panel"
          :class="{ 'is-loading': loading }"
          :aria-busy="loading"
          aria-labelledby="period-title"
        >
          <div class="card-line">
            <h2 id="period-title">{{ label }}</h2>
            <span v-if="days !== label" class="muted small">{{ days }}</span>
          </div>
          <div class="figures">
            <FlowFigure
              label="Entró"
              tone="income"
              :value="totals.income"
              :currency="currency"
              :hidden="hidden"
              :hint="hint('income')"
              :selected="metric === 'income'"
              @select="metric = 'income'"
            />
            <FlowFigure
              label="Salió"
              :value="totals.expense"
              :currency="currency"
              :hidden="hidden"
              :hint="hint('expense')"
              :selected="metric === 'expense'"
              @select="metric = 'expense'"
            />
            <FlowFigure
              label="Quedó"
              :tone="totals.net < 0n && !hidden ? 'negative' : undefined"
              :value="totals.net"
              :currency="currency"
              :hidden="hidden"
              :hint="hint('net')"
            />
          </div>
          <p class="stats-change muted">
            <strong v-if="change?.amount" :class="{ 'is-good': change.good }">
              {{ change.amount }}
            </strong>
            {{ change?.rest }}
          </p>
          <PaceChart v-if="pace" v-bind="pace" :money="money" />
        </section>
        <section v-else class="card stats-panel" :class="{ 'is-loading': loading }">
          <h2>{{ label }}</h2>
          <EmptyState
            compact
            title="No hay ingresos o gastos en este período."
            :message="
              span
                ? 'Toca otra barra para ver un período anterior, o registra un movimiento y aparecerá aquí.'
                : 'Prueba con otras fechas o registra un movimiento y aparecerá aquí.'
            "
          />
        </section>
      </div>

      <section
        v-if="view && totals"
        class="card stats-panel"
        :class="{ 'is-loading': loading }"
        :aria-busy="loading"
        aria-label="Reparto"
      >
        <div v-if="splits" class="text-tabs" role="group" aria-label="Repartir">
          <button type="button" :aria-pressed="!byAccount" @click="byAccount = false">
            Por categoría
          </button>
          <button type="button" :aria-pressed="byAccount" @click="byAccount = true">
            Por cuenta
          </button>
        </div>
        <h2 v-else class="text-tabs-title">Por categoría</h2>

        <p v-if="!totals[metric]" class="muted">Sin {{ nouns[metric] }} en este período.</p>
        <template v-else-if="splits && byAccount">
          <AccountRanking
            v-if="perAccount"
            :key="metric"
            :accounts="ownAccounts"
            :totals="perAccount"
            :kind="metric"
            :total="totals[metric]"
            :money="money"
            @open="(account) => movementsOf({ accountId: account.id })"
          />
          <p v-else-if="accountsFailed" class="card-line muted small" role="alert">
            No pudimos cargar las cuentas.
            <button type="button" class="link-button" @click="loadAccounts(true)">
              Reintentar
            </button>
          </p>
          <div v-else class="skeleton-stack" role="status" aria-label="Cargando cuentas">
            <span v-for="n in 3" :key="n" class="skeleton" style="height: 48px" />
          </div>
        </template>
        <CategoryRanking
          v-else
          :key="metric"
          v-model:all="all"
          :rows="rows"
          :kind="metric"
          :previous="rowsBefore"
          :phrase="phrase"
          :categories="categoryById"
          :money="money"
          :limit="wide ? 8 : 5"
          @open="(row) => (opened = row)"
        />
      </section>
      <div v-else-if="!view" class="card skeleton-stack" aria-hidden="true">
        <span v-for="n in 6" :key="n" class="skeleton" style="height: 48px" />
      </div>
    </div>

    <CategoryNotesSheet
      v-if="view"
      :row="opened"
      :category="categoryById.get(opened?.id ?? '')"
      :workspace-id="workspace?.id ?? ''"
      :filters="{
        from: apiDate(view.range.from),
        to: apiDate(view.range.to),
        accountId: view.accountId || undefined,
      }"
      :period="rangeDays(view.range) > 1 ? days : label"
      :money="money"
      @close="opened = null"
      @movements="(row) => row.id && movementsOf({ categoryId: row.id })"
    />
  </section>
</template>
