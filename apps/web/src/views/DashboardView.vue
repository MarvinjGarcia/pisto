<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { Eye, EyeOff } from '@lucide/vue'
import { useRouter } from 'vue-router'
import { listAccounts, type Account } from '../lib/accounts'
import { listCategories, type Category } from '../lib/categories'
import { apiDate, formatRange, formatWeekday } from '../lib/format'
import { formatAmount } from '../lib/money'
import { listMovements, type Movement } from '../lib/transactions'
import {
  balanceOf,
  categoriesFor,
  getBalanceSeries,
  getStatistics,
  lastBalance,
  seriesFor,
  totalsFor,
  type BalanceSeries,
  type CategoryTotal,
  type Statistics,
} from '../lib/statistics'
import { useHideBalances } from '../composables/useHideBalances'
import { useUiStore } from '../stores/ui'
import { useProfile, useWorkspace } from '../modules/finance/workspace'
import CategoryBreakdown from '../components/charts/CategoryBreakdown.vue'
import DailyBars from '../components/charts/DailyBars.vue'
import SparklineChart from '../components/charts/SparklineChart.vue'
import StatTrio from '../components/charts/StatTrio.vue'
import MovementRow from '../components/MovementRow.vue'
import BalanceFigure from '../components/ui/BalanceFigure.vue'
import EmptyState from '../components/ui/EmptyState.vue'
import SegmentedControl from '../components/ui/SegmentedControl.vue'

const workspace = useWorkspace()
const profile = useProfile()
const ui = useUiStore()
const router = useRouter()
const { hidden, toggle } = useHideBalances()
const abort = new AbortController()

const accounts = ref<Account[] | null>(null)
const categories = ref<Category[]>([])
const month = ref<Statistics | null>(null)
const days = ref<Statistics | null>(null)
const balance = ref<BalanceSeries | null>(null)
const recent = ref<Movement[]>([])
const currency = ref('')
const loading = ref(true)
const error = ref('')
const partial = ref(false)
let request = 0

const now = () => new Date()
const today = () => {
  const d = now()
  return new Date(d.getFullYear(), d.getMonth(), d.getDate())
}
const monthStart = () => new Date(today().getFullYear(), today().getMonth(), 1)
const thirtyDays = () => new Date(today().getFullYear(), today().getMonth(), today().getDate() - 29)

const greeting = computed(() => profile.value.name.split(/\s+/)[0] || workspace.value?.name || '')
const included = computed(() => (accounts.value ?? []).filter((a) => a.include_in_total))
const totals = computed(() => {
  const result: Record<string, bigint> = {}
  for (const account of included.value)
    result[account.currency] = (result[account.currency] ?? 0n) + BigInt(account.balance_minor)
  return result
})
const codes = computed(() => Object.keys(totals.value).sort())
const activeAccounts = computed(() => (accounts.value ?? []).filter((a) => !a.archived_at))
const monthTotals = computed(() =>
  month.value ? totalsFor(month.value, currency.value) : undefined,
)
const previous = computed(() =>
  month.value?.previous?.totals.find((t) => t.currency === currency.value),
)
const daily = computed(() => (days.value ? seriesFor(days.value, currency.value) : []))
const dailyTotal = computed(() => daily.value.reduce((sum, point) => sum + point.expense, 0n))
const currencyBalance = computed(() =>
  balance.value ? balanceOf(balance.value, currency.value) : undefined,
)
const expenseRows = computed(() =>
  month.value ? categoriesFor(month.value, currency.value, 'expense') : [],
)
const categoryById = computed(() => new Map(categories.value.map((c) => [c.id, c])))
const delta = computed(() => {
  const series = currencyBalance.value
  return series ? lastBalance(series) - series.start : null
})

async function optional<T>(load: () => Promise<T>): Promise<T | null> {
  try {
    return await load()
  } catch {
    return null
  }
}

async function load(silent = false) {
  const ws = workspace.value?.id
  if (!ws) return
  const id = ++request
  loading.value = true
  if (!silent) error.value = ''
  const to = apiDate(today())
  try {
    // Todo se pide a la vez; solo las cuentas pueden hacer fallar la pantalla.
    const accountsRequest = listAccounts(ws, abort.signal, 'all')
    const [cats, monthStats, dayStats, series, page] = await Promise.all([
      optional(() => listCategories(ws, abort.signal, 'all')),
      optional(() =>
        getStatistics(
          ws,
          { from: apiDate(monthStart()), to, granularity: 'month', compare: 'previous' },
          abort.signal,
        ),
      ),
      optional(() =>
        getStatistics(ws, { from: apiDate(thirtyDays()), to, granularity: 'day' }, abort.signal),
      ),
      optional(() =>
        getBalanceSeries(ws, { from: apiDate(thirtyDays()), to, granularity: 'day' }, abort.signal),
      ),
      optional(() => listMovements(ws, { offset: 0, limit: 5 }, abort.signal)),
    ])
    const list = await accountsRequest
    if (id !== request) return
    accounts.value = list
    categories.value = cats ?? []
    month.value = monthStats
    days.value = dayStats
    balance.value = series
    recent.value = page?.items ?? []
    partial.value = !monthStats || !dayStats || !series
    if (!codes.value.includes(currency.value))
      currency.value = codes.value.includes(workspace.value?.base_currency ?? '')
        ? (workspace.value?.base_currency ?? '')
        : (codes.value[0] ?? '')
    error.value = ''
  } catch (cause) {
    if (!abort.signal.aborted && id === request && !(silent && accounts.value))
      error.value = cause instanceof Error ? cause.message : 'No pudimos cargar el resumen.'
  } finally {
    if (id === request) loading.value = false
  }
}

function openCategory(row: CategoryTotal) {
  void router.push({
    path: '/dashboard/transactions',
    query: {
      kind: 'expense',
      categoryId: row.id ?? undefined,
      from: apiDate(monthStart()),
      to: apiDate(today()),
    },
  })
}
const money = (value: bigint) => (hidden.value ? '••••' : formatAmount(value, currency.value))
const trendLabel = computed(() => {
  const series = currencyBalance.value
  return series
    ? `Tendencia del saldo en 30 días: de ${money(series.start)} a ${money(lastBalance(series))}`
    : ''
})
const sparkValues = computed(() => currencyBalance.value?.points.map((p) => p.balance) ?? [])
const sparkAt = (i: number) => {
  const point = currencyBalance.value?.points[i]
  return point ? `${formatWeekday(point.period)} · ${money(point.balance)}` : ''
}
const dailyAt = (i: number) => {
  const point = daily.value[i]
  return point ? `${formatWeekday(point.period)} · ${money(point.expense)}` : ''
}

onMounted(() => void load())
onUnmounted(() => abort.abort())
watch(
  () => ui.dataVersion,
  () => void load(true),
)
</script>

<template>
  <section class="page home">
    <header class="page-head">
      <h1>{{ greeting ? `Hola, ${greeting}` : 'Inicio' }}</h1>
      <div class="page-tools">
        <button
          type="button"
          class="icon-button"
          :aria-label="hidden ? 'Mostrar saldos' : 'Ocultar saldos'"
          :aria-pressed="hidden"
          @click="toggle"
        >
          <component :is="hidden ? EyeOff : Eye" :size="20" aria-hidden="true" />
        </button>
      </div>
    </header>

    <div
      v-if="loading && !accounts"
      class="skeleton-stack"
      role="status"
      aria-label="Cargando tu resumen"
    >
      <span class="skeleton" style="width: 90px; height: 14px" />
      <span class="skeleton" style="width: 260px; height: 56px; border-radius: 12px" />
      <span class="skeleton" style="width: 180px; height: 16px" />
      <span class="skeleton" style="width: 100%; height: 72px; border-radius: 12px" />
    </div>
    <div v-else-if="error || !accounts" class="notice-error" role="alert">
      <p>{{ error || 'No pudimos cargar los saldos.' }}</p>
      <button type="button" class="btn btn-outline btn-small" @click="load()">Reintentar</button>
    </div>

    <template v-else>
      <EmptyState
        v-if="!currency"
        title="Aún no tienes cuentas en este espacio."
        message="Crea tu primera cuenta (efectivo, banco o tarjeta) y empieza a registrar tu dinero."
      >
        <RouterLink class="btn btn-primary" to="/dashboard/accounts">Ir a Cuentas</RouterLink>
      </EmptyState>

      <template v-else>
        <div class="home-grid">
          <section class="home-main" aria-labelledby="balance-title">
            <h2 id="balance-title" class="muted small">Saldo total</h2>
            <BalanceFigure :minor="totals[currency] ?? 0n" :currency="currency" :hidden="hidden" />
            <div class="balance-row">
              <p
                v-if="delta !== null"
                class="balance-delta tabular"
                :class="{ 'is-up': delta > 0n && !hidden }"
              >
                <template v-if="delta === 0n">Sin cambios en 30 días</template>
                <template v-else
                  >{{ delta > 0n ? '↑' : '↓' }}
                  {{ hidden ? '••••' : formatAmount(delta < 0n ? -delta : delta, currency) }} en 30
                  días</template
                >
              </p>
              <SegmentedControl
                v-if="codes.length > 1"
                v-model="currency"
                name="currency"
                label="Moneda"
                :options="codes.map((code) => ({ value: code, label: code }))"
              />
            </div>
            <SparklineChart
              v-if="sparkValues.length > 1"
              :values="sparkValues"
              :caption="'Saldo de los últimos 30 días'"
              :caption-at="sparkAt"
              :label="trendLabel"
            />
            <p v-if="partial" class="muted small">
              No pudimos cargar todas las gráficas.
              <button type="button" class="btn btn-ghost btn-small" @click="load()">
                Reintentar
              </button>
            </p>
          </section>

          <section v-if="monthTotals" class="home-side" aria-labelledby="month-title">
            <div class="section-head">
              <h2 id="month-title">Este mes</h2>
              <span class="muted small">{{ formatRange(monthStart(), today()) }}</span>
            </div>
            <StatTrio
              :totals="monthTotals"
              :previous="previous"
              :currency="currency"
              :hidden="hidden"
            />
          </section>
        </div>

        <div class="home-grid">
          <section v-if="daily.length && dailyTotal > 0n" aria-labelledby="daily-title">
            <div class="section-head">
              <h2 id="daily-title">Gasto diario</h2>
              <span class="muted small">Últimos 30 días</span>
            </div>
            <DailyBars
              :values="daily.map((p) => p.expense)"
              :caption="`${money(dailyTotal)} en gastos`"
              :caption-at="dailyAt"
              :label="`Gasto diario de los últimos 30 días, ${money(dailyTotal)} en total`"
            />
          </section>
          <section v-if="expenseRows.length" aria-labelledby="cats-title">
            <div class="section-head">
              <h2 id="cats-title">En qué gastas</h2>
              <span class="muted small">Este mes</span>
            </div>
            <CategoryBreakdown
              :rows="expenseRows"
              :currency="currency"
              kind="expense"
              compact
              @select="openCategory"
            />
          </section>
        </div>

        <section v-if="activeAccounts.length" aria-labelledby="accounts-title">
          <div class="section-head">
            <h2 id="accounts-title">Cuentas</h2>
            <RouterLink class="btn btn-ghost btn-small" to="/dashboard/accounts"
              >Ver todas</RouterLink
            >
          </div>
          <ul class="account-strip">
            <li v-for="account in activeAccounts" :key="account.id">
              <span class="muted small">{{ account.name }}</span>
              <strong class="tabular">{{
                hidden ? '••••' : formatAmount(account.balance_minor, account.currency)
              }}</strong>
            </li>
          </ul>
        </section>

        <section v-if="recent.length" aria-labelledby="recent-title">
          <div class="section-head">
            <h2 id="recent-title">Últimos movimientos</h2>
            <RouterLink class="btn btn-ghost btn-small" to="/dashboard/transactions"
              >Ver todos</RouterLink
            >
          </div>
          <ul class="movement-list">
            <li v-for="movement in recent" :key="movement.id">
              <MovementRow
                :movement="movement"
                :category="
                  movement.category_id ? categoryById.get(movement.category_id) : undefined
                "
                @open="router.push('/dashboard/transactions')"
              />
            </li>
          </ul>
        </section>
      </template>
    </template>
  </section>
</template>
