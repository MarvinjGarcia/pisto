<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { Table2 } from '@lucide/vue'
import { useRouter } from 'vue-router'
import { listAccounts, type Account } from '../../../lib/accounts'
import { formatVariation, variationPercent } from '../../../lib/chartMath'
import { apiDate, parseApiDay } from '../../../lib/format'
import { formatAmount } from '../../../lib/money'
import {
  getStatistics,
  categoriesFor,
  seriesFor,
  totalsFor,
  type CategoryTotal,
  type Statistics,
} from '../../../lib/statistics'
import {
  granularityFor,
  periodCaption,
  periodNames,
  periodOrder,
  periodRangeText,
  rangeFor,
  type StatsPeriod,
  type StatsRange,
} from '../../../lib/statsPeriods'
import { useUiStore } from '../../../stores/ui'
import CategoryBreakdown from '../../../components/charts/CategoryBreakdown.vue'
import FlowBars from '../../../components/charts/FlowBars.vue'
import StatTrio from '../../../components/charts/StatTrio.vue'
import EmptyState from '../../../components/ui/EmptyState.vue'
import SegmentedControl from '../../../components/ui/SegmentedControl.vue'
import { useWorkspace } from '../workspace'

const workspace = useWorkspace()
const ui = useUiStore()
const router = useRouter()
const abort = new AbortController()

const period = ref<StatsPeriod>('days30')
const customFrom = ref('')
const customTo = ref('')
const custom = ref<StatsRange | undefined>()
const accountId = ref('')
const currency = ref('')
const kind = ref<'expense' | 'income'>('expense')
const selected = ref<number | null>(null)
const table = ref(false)
const accounts = ref<Account[]>([])
const report = ref<Statistics | null>(null)
const loading = ref(true)
const error = ref('')
const rangeError = ref('')
let request = 0

const range = computed(() => rangeFor(period.value, new Date(), custom.value))
const periodTitle = computed(() =>
  period.value === 'custom'
    ? periodRangeText(range.value.from, range.value.to)
    : periodNames[period.value].toLowerCase(),
)
const currencies = computed(() => report.value?.totals.map((t) => t.currency) ?? [])
const total = computed(() => (report.value ? totalsFor(report.value, currency.value) : undefined))
const previousTotal = computed(() =>
  report.value?.previous?.totals.find((t) => t.currency === currency.value),
)
const points = computed(() => (report.value ? seriesFor(report.value, currency.value) : []))
const rows = computed(() =>
  report.value ? categoriesFor(report.value, currency.value, kind.value) : [],
)
const selectedPoint = computed(() =>
  selected.value === null ? null : (points.value[selected.value] ?? null),
)
const activeAccounts = computed(() => accounts.value.filter((a) => !a.archived_at))

const delta = computed(() => {
  if (!report.value?.previous || !total.value) return null
  const before = previousTotal.value?.expense
  const change = before === undefined ? null : variationPercent(total.value.expense, before)
  if (change === null)
    return { text: 'Sin gastos en el período anterior para comparar.', good: false }
  if (change === 0) return { text: 'Igual que el período anterior', good: false }
  return {
    text: `${change > 0 ? '↑' : '↓'} ${formatVariation(change)} ${change > 0 ? 'más' : 'menos'} que el período anterior`,
    good: change < 0,
  }
})

async function load() {
  const ws = workspace.value?.id
  if (!ws) return
  const id = ++request
  loading.value = true
  error.value = ''
  selected.value = null
  try {
    const result = await getStatistics(
      ws,
      {
        from: apiDate(range.value.from),
        to: apiDate(range.value.to),
        granularity: granularityFor(range.value),
        compare: 'previous',
        accountId: accountId.value || undefined,
        currency: undefined,
      },
      abort.signal,
    )
    if (id !== request) return
    report.value = result
    const codes = result.totals.map((t) => t.currency)
    if (!codes.includes(currency.value))
      currency.value = codes.includes(workspace.value?.base_currency ?? '')
        ? (workspace.value?.base_currency ?? '')
        : (codes[0] ?? '')
  } catch (cause) {
    if (!abort.signal.aborted && id === request) {
      report.value = null
      error.value = cause instanceof Error ? cause.message : 'No pudimos cargar las estadísticas.'
    }
  } finally {
    if (id === request) loading.value = false
  }
}

function choose(value: StatsPeriod) {
  period.value = value
  rangeError.value = ''
  if (value !== 'custom') void load()
}
function applyCustom() {
  if (!customFrom.value || !customTo.value) {
    rangeError.value = 'Elige las dos fechas.'
    return
  }
  const from = parseApiDay(customFrom.value)
  const to = parseApiDay(customTo.value)
  if (from > to) {
    rangeError.value = 'La fecha inicial no puede ser posterior a la final.'
    return
  }
  rangeError.value = ''
  custom.value = { from, to }
  void load()
}
function openCategory(row: CategoryTotal) {
  void router.push({
    path: '/dashboard/transactions',
    query: {
      kind: kind.value,
      categoryId: row.id ?? undefined,
      accountId: accountId.value || undefined,
      from: apiDate(range.value.from),
      to: apiDate(range.value.to),
    },
  })
}
const money = (value: bigint) => formatAmount(value, currency.value)

onMounted(async () => {
  if (workspace.value)
    void listAccounts(workspace.value.id, abort.signal, 'all')
      .then((list) => (accounts.value = list))
      .catch(() => undefined)
  await load()
})
onUnmounted(() => abort.abort())
watch(
  () => ui.dataVersion,
  () => void load(),
)
</script>

<template>
  <section class="page">
    <header class="page-head"><h1>Estadísticas</h1></header>

    <div class="chip-row" role="group" aria-label="Período">
      <button
        v-for="option in periodOrder"
        :key="option"
        type="button"
        class="chip"
        :class="{ 'is-selected': period === option }"
        :aria-pressed="period === option"
        @click="choose(option)"
      >
        {{ periodNames[option] }}
      </button>
    </div>
    <form v-if="period === 'custom'" class="range-form" @submit.prevent="applyCustom">
      <label class="field"><span>Desde</span><input v-model="customFrom" type="date" /></label>
      <label class="field"><span>Hasta</span><input v-model="customTo" type="date" /></label>
      <button type="submit" class="btn btn-outline">Consultar</button>
      <p v-if="rangeError" class="form-error" role="alert">{{ rangeError }}</p>
    </form>

    <div class="filter-line">
      <label class="field inline">
        <span>Cuenta</span>
        <select v-model="accountId" @change="load">
          <option value="">Todas</option>
          <option v-for="account in activeAccounts" :key="account.id" :value="account.id">
            {{ account.name }} · {{ account.currency }}
          </option>
        </select>
      </label>
      <SegmentedControl
        v-if="currencies.length > 1"
        v-model="currency"
        name="stats-currency"
        label="Moneda"
        :options="currencies.map((code) => ({ value: code, label: code }))"
        @update:model-value="selected = null"
      />
    </div>

    <div v-if="error" class="notice-error" role="alert">
      <p>{{ error }}</p>
      <button type="button" class="btn btn-outline btn-small" @click="load">Reintentar</button>
    </div>
    <div
      v-else-if="!report"
      class="skeleton-stack"
      role="status"
      aria-label="Cargando estadísticas"
    >
      <span class="skeleton" style="width: 160px; height: 14px" />
      <span class="skeleton" style="width: 220px; height: 40px; border-radius: 12px" />
      <span class="skeleton" style="width: 100%; height: 72px; border-radius: 12px" />
      <span class="skeleton" style="width: 100%; height: 220px; border-radius: 12px" />
    </div>

    <div v-else class="stats-body" :class="{ 'is-loading': loading }" :aria-busy="loading">
      <EmptyState
        v-if="!total"
        title="No hay ingresos o gastos en este período."
        message="Prueba con otro período o registra un movimiento: aquí verás cómo evolucionan tus ingresos y gastos."
      />
      <template v-else>
        <section aria-labelledby="stats-headline">
          <p id="stats-headline" class="muted">Gastos · {{ periodTitle }}</p>
          <p class="stats-headline tabular">{{ money(total.expense) }}</p>
          <p v-if="delta" class="stats-delta" :class="{ 'is-good': delta.good }">
            {{ delta.text }}
          </p>
          <p v-if="report.previous" class="muted small">
            Período anterior:
            {{
              periodRangeText(parseApiDay(report.previous.from), parseApiDay(report.previous.to))
            }}
          </p>
        </section>

        <StatTrio :totals="total" :previous="previousTotal" :currency="currency" />

        <section aria-labelledby="flow-title">
          <div class="section-head">
            <h2 id="flow-title">Ingresos y gastos</h2>
            <span class="legend">
              <span
                ><i
                  class="swatch"
                  style="background: var(--color-chart-income)"
                  aria-hidden="true"
                />Ingresos</span
              >
              <span
                ><i
                  class="swatch"
                  style="background: var(--color-chart-expense)"
                  aria-hidden="true"
                />Gastos</span
              >
            </span>
          </div>
          <FlowBars
            v-model="selected"
            :points="points"
            :granularity="report.granularity"
            :currency="currency"
          />
          <p class="readout" aria-live="polite">
            <template v-if="selectedPoint">
              <strong>{{ periodCaption(selectedPoint.period, report.granularity) }}</strong>
              <span class="tabular">Ingresos {{ money(selectedPoint.income) }}</span>
              <span class="tabular">Gastos {{ money(selectedPoint.expense) }}</span>
              <span class="tabular"
                >Neto {{ formatAmount(selectedPoint.net, currency, { signed: true }) }}</span
              >
            </template>
            <span v-else class="muted">Elige una barra para ver el detalle de ese tramo.</span>
          </p>
          <button
            type="button"
            class="btn btn-ghost btn-small"
            :aria-expanded="table"
            @click="table = !table"
          >
            <Table2 :size="16" aria-hidden="true" />
            {{ table ? 'Ocultar tabla' : 'Ver como tabla' }}
          </button>
          <div v-if="table" class="table-wrap">
            <table class="data-table tabular">
              <caption class="visually-hidden">
                Ingresos, gastos y neto por tramo
              </caption>
              <thead>
                <tr>
                  <th scope="col">Tramo</th>
                  <th scope="col">Ingresos</th>
                  <th scope="col">Gastos</th>
                  <th scope="col">Neto</th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="point in points" :key="point.period.getTime()">
                  <th scope="row">{{ periodCaption(point.period, report.granularity) }}</th>
                  <td>{{ money(point.income) }}</td>
                  <td>{{ money(point.expense) }}</td>
                  <td>{{ formatAmount(point.net, currency, { signed: true }) }}</td>
                </tr>
              </tbody>
            </table>
          </div>
        </section>

        <section aria-labelledby="cats-title">
          <div class="section-head">
            <h2 id="cats-title">Por categoría</h2>
            <SegmentedControl
              v-model="kind"
              name="stats-kind"
              label="Tipo"
              :options="[
                { value: 'expense', label: 'Gastos' },
                { value: 'income', label: 'Ingresos' },
              ]"
            />
          </div>
          <CategoryBreakdown
            v-if="rows.length"
            :rows="rows"
            :currency="currency"
            :kind="kind"
            @select="openCategory"
          />
          <p v-else class="muted">
            No hay {{ kind === 'expense' ? 'gastos' : 'ingresos' }} en este período.
          </p>
        </section>
      </template>
    </div>
  </section>
</template>
