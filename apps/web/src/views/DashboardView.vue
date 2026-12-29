<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { ChevronDown, ChevronUp } from '@lucide/vue'
import { listAccounts, type Account } from '../lib/accounts'
import { listCategories, type Category } from '../lib/categories'
import { monthName } from '../lib/dateRanges'
import { apiDate, formatDay, formatWeekday, startOfDay } from '../lib/format'
import { formatAmount } from '../lib/money'
import { dateBoundary, listMovements, type Movement } from '../lib/transactions'
import {
  balanceOf,
  getBalanceSeries,
  getStatistics,
  lastBalance,
  totalsFor,
  type BalanceSeries,
  type Statistics,
} from '../lib/statistics'
import {
  defaultFront,
  flowIn,
  frontAccount,
  lastAccount,
  payingAccount,
  saveFrontAccount,
  type MoneyFlow,
} from '../lib/wallet'
import { useHideBalances } from '../composables/useHideBalances'
import { useMovementDetail } from '../composables/useMovementDetail'
import { useUiStore } from '../stores/ui'
import { useWorkspace } from '../modules/finance/workspace'
import SparklineChart from '../components/charts/SparklineChart.vue'
import PendingBanner from '../components/inbox/PendingBanner.vue'
import MovementDetail from '../components/MovementDetail.vue'
import MovementRow from '../components/MovementRow.vue'
import BalanceFigure from '../components/ui/BalanceFigure.vue'
import EmptyState from '../components/ui/EmptyState.vue'
import HideBalancesButton from '../components/ui/HideBalancesButton.vue'
import SegmentedControl from '../components/ui/SegmentedControl.vue'
import WalletStack from '../components/wallet/WalletStack.vue'

/** Cuántos movimientos de la cuenta de delante se enseñan. */
const recentLimit = 8

const workspace = useWorkspace()
const ui = useUiStore()
const router = useRouter()
const { hidden } = useHideBalances()
const { detail, busy, correct, repeat, cancel, restore } = useMovementDetail(
  () => workspace.value?.id,
)
const abort = new AbortController()

const accounts = ref<Account[] | null>(null)
const categories = ref<Category[]>([])
const month = ref<Statistics | null>(null)
const balance = ref<BalanceSeries | null>(null)
const currency = ref('')
const frontId = ref('')
const expanded = ref(false)
const loading = ref(true)
const error = ref('')
const partial = ref(false)
let request = 0

const today = () => startOfDay(new Date())
const monthStart = () => new Date(today().getFullYear(), today().getMonth(), 1)
const thirtyDays = () => new Date(today().getFullYear(), today().getMonth(), today().getDate() - 29)
/** «dic»: el mes, corto, para las tarjetas. */
const shortMonth = computed(() => formatDay(monthStart()).replace(/^\d+\s/, ''))

const canWrite = computed(() => ['owner', 'admin', 'member'].includes(workspace.value?.role ?? ''))
const totals = computed(() => {
  const result: Record<string, bigint> = {}
  for (const account of (accounts.value ?? []).filter((a) => a.include_in_total))
    result[account.currency] = (result[account.currency] ?? 0n) + BigInt(account.balance_minor)
  return result
})
const codes = computed(() => Object.keys(totals.value).sort())
const wallet = computed(() => (accounts.value ?? []).filter((a) => !a.archived_at))
const accountById = computed(() => new Map((accounts.value ?? []).map((a) => [a.id, a])))
const categoryById = computed(() => new Map(categories.value.map((c) => [c.id, c])))
/** Archivadas que siguen sumando: el mazo abierto las nombra para que el total cuadre. */
const archived = computed(() =>
  (accounts.value ?? []).filter(
    (a) =>
      a.archived_at &&
      a.include_in_total &&
      a.currency === currency.value &&
      BigInt(a.balance_minor) !== 0n,
  ),
)
const front = computed(
  () =>
    wallet.value.find((a) => a.id === frontId.value) ??
    defaultFront(wallet.value, workspace.value?.base_currency ?? ''),
)

/** Lo que te queda del mes; con los saldos ocultos, o sin movimientos, no se dice. */
const monthLeft = computed(() => {
  const row = month.value ? totalsFor(month.value, currency.value) : undefined
  if (!row || hidden.value || (row.income === 0n && row.expense === 0n)) return null
  const left = row.income - row.expense
  const amount = formatAmount(left < 0n ? -left : left, currency.value)
  const name = monthName(monthStart())
  return left < 0n
    ? { over: true, text: `Te pasaste ${amount} en ${name}` }
    : { over: false, text: `Te quedan ${amount} de ${name}` }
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
  // Todo se pide a la vez y cada cosa sale en cuanto llega; solo las cuentas pueden hacer fallar la
  // pantalla.
  const extras = Promise.all([
    optional(() => listCategories(ws, abort.signal, 'all')),
    optional(() =>
      getStatistics(ws, { from: apiDate(monthStart()), to, granularity: 'month' }, abort.signal),
    ),
    optional(() =>
      getBalanceSeries(ws, { from: apiDate(thirtyDays()), to, granularity: 'day' }, abort.signal),
    ),
  ])
  try {
    const list = await listAccounts(ws, abort.signal, 'all')
    if (id !== request) return
    accounts.value = list
    const base = workspace.value?.base_currency ?? ''
    if (!codes.value.includes(currency.value))
      currency.value = codes.value.includes(base) ? base : (codes.value[0] ?? base)
    if (!frontId.value) frontId.value = frontAccount(ws)
    error.value = ''
  } catch (cause) {
    if (!abort.signal.aborted && id === request && !(silent && accounts.value))
      error.value = cause instanceof Error ? cause.message : 'No pudimos cargar tus cuentas.'
  } finally {
    if (id === request) loading.value = false
  }
  const [cats, monthStats, series] = await extras
  if (id !== request) return
  categories.value = cats ?? categories.value
  month.value = monthStats
  balance.value = series
  partial.value = !monthStats || !series
}

// ------------------------------------------------------------------ la cuenta de delante
interface FrontData {
  items: Movement[]
  total: number
  flow?: MoneyFlow
}
/** Lo ya pedido de cada cuenta, para que volver a una sea al instante. */
const seen = ref(new Map<string, FrontData>())
const frontFailed = ref(false)
let frontRequest = 0
const frontData = computed(() => (front.value ? seen.value.get(front.value.id) : undefined))

async function loadFront(account: Account) {
  const ws = workspace.value?.id
  if (!ws) return
  const id = ++frontRequest
  frontFailed.value = false
  const [page, flow] = await Promise.all([
    optional(() => listMovements(ws, { limit: recentLimit, accountId: account.id }, abort.signal)),
    optional(() =>
      listMovements(
        ws,
        {
          limit: 1,
          accountId: account.id,
          from: dateBoundary(apiDate(monthStart())),
          includeCancelled: false,
        },
        abort.signal,
      ),
    ),
  ])
  if (page)
    seen.value.set(account.id, {
      items: page.items,
      total: page.total,
      flow: flow ? flowIn(flow.summary, account.currency) : undefined,
    })
  if (id === frontRequest) frontFailed.value = !page && !abort.signal.aborted
}
watch(
  () => front.value?.id,
  () => {
    frontFailed.value = false
    if (front.value && !frontData.value) void loadFront(front.value)
  },
)

function select(id: string) {
  frontId.value = id
  if (workspace.value) saveFrontAccount(workspace.value.id, id)
}

// ------------------------------------------------------------------ el atajo de la tarjeta
/**
 * Una tarjeta de crédito con deuda se paga. Con los saldos ocultos se ofrece siempre: que cambiara
 * diría si debes algo.
 */
const pays = (account: Account) =>
  account.kind === 'credit' && (BigInt(account.balance_minor) < 0n || hidden.value)
const action = computed(() =>
  front.value && canWrite.value && payingAccount(wallet.value, front.value)
    ? pays(front.value)
      ? 'Pagar'
      : 'Transferir'
    : undefined,
)
function act(account: Account) {
  if (!pays(account)) return ui.startMovement({ kind: 'transfer', accountId: account.id })
  const from = payingAccount(wallet.value, account, lastAccount(workspace.value?.id ?? ''))
  if (from) ui.startMovement({ kind: 'transfer', accountId: from.id, destinationId: account.id })
}

// ------------------------------------------------------------------ la línea de 30 días
const currencyBalance = computed(() =>
  balance.value ? balanceOf(balance.value, currency.value) : undefined,
)
const delta = computed(() => {
  const series = currencyBalance.value
  return series ? lastBalance(series) - series.start : null
})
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

onMounted(() => void load())
onUnmounted(() => abort.abort())
watch(
  () => ui.dataVersion,
  () => {
    void load(true)
    // Lo que se ve se actualiza en su sitio; lo de las demás se vuelve a pedir al traerlas.
    const current = front.value
    for (const id of seen.value.keys()) if (id !== current?.id) seen.value.delete(id)
    if (current) void loadFront(current)
  },
)
</script>

<template>
  <section class="page home">
    <h1 class="visually-hidden">Billetera</h1>

    <div
      v-if="loading && !accounts"
      class="home-grid"
      role="status"
      aria-label="Cargando tu billetera"
    >
      <div class="home-column">
        <div class="skeleton-stack">
          <span class="skeleton" style="width: 110px; height: 14px" />
          <span class="skeleton" style="width: 260px; height: 50px; border-radius: 12px" />
        </div>
        <span class="skeleton wallet-skeleton" />
      </div>
      <div class="home-column">
        <div class="skeleton-list" aria-hidden="true">
          <div v-for="n in 5" :key="n" class="skeleton-row">
            <span class="skeleton" style="width: 40px; height: 40px" />
            <span class="skeleton-lines">
              <span
                class="skeleton"
                :style="{ width: `${120 + (n % 3) * 40}px`, height: '14px' }"
              />
              <span class="skeleton" :style="{ width: `${80 + (n % 2) * 40}px`, height: '10px' }" />
            </span>
          </div>
        </div>
      </div>
    </div>
    <div v-else-if="error || !accounts" class="notice-error" role="alert">
      <p>{{ error || 'No pudimos cargar los saldos.' }}</p>
      <button type="button" class="btn btn-outline btn-small" @click="load()">Reintentar</button>
    </div>

    <EmptyState
      v-else-if="!front"
      title="Aún no tienes cuentas en este espacio."
      :message="
        canWrite
          ? 'Crea tu primera cuenta (efectivo, banco o tarjeta) y empieza a registrar tu dinero.'
          : 'Cuando alguien cree una cuenta en este espacio, la verás aquí.'
      "
    >
      <RouterLink
        v-if="canWrite"
        class="btn btn-primary"
        :to="{ path: '/dashboard/accounts', query: { create: '1' } }"
        >Crear mi primera cuenta</RouterLink
      >
    </EmptyState>

    <!-- La billetera a un lado y sus movimientos al otro; en pantallas angostas, uno tras otro, con la
         línea de 30 días al final. -->
    <div v-else class="home-grid">
      <div class="home-column">
        <header class="home-total">
          <div class="home-total-head">
            <p class="muted">Tienes en total</p>
            <SegmentedControl
              v-if="codes.length > 1"
              v-model="currency"
              name="currency"
              label="Moneda"
              :options="codes.map((code) => ({ value: code, label: code }))"
            />
            <HideBalancesButton />
          </div>
          <RouterLink class="home-figure" to="/dashboard/accounts" title="Ver tus cuentas">
            <BalanceFigure :minor="totals[currency] ?? 0n" :currency="currency" :hidden="hidden" />
          </RouterLink>
          <Transition name="month-pill">
            <RouterLink
              v-if="monthLeft"
              class="month-pill tabular"
              :class="{ 'is-over': monthLeft.over }"
              to="/dashboard/statistics"
            >
              <component
                :is="monthLeft.over ? ChevronDown : ChevronUp"
                :size="16"
                aria-hidden="true"
              />
              {{ monthLeft.text }}
            </RouterLink>
          </Transition>
        </header>

        <WalletStack
          v-model:expanded="expanded"
          :accounts="wallet"
          :front="front.id"
          :currency="currency"
          :hidden="hidden"
          :month="shortMonth"
          :flow="frontData?.flow"
          :action="action"
          :archived="archived"
          :can-create="canWrite"
          @select="select"
          @open="router.push(`/dashboard/accounts/${front.id}`)"
          @act="act"
        />

        <section
          v-if="sparkValues.length > 1 || partial"
          class="card home-trend"
          aria-labelledby="trend-title"
        >
          <div class="section-head">
            <h2 id="trend-title">Tu saldo en 30 días</h2>
            <p
              v-if="delta !== null"
              class="balance-delta tabular small"
              :class="{ 'is-up': delta > 0n && !hidden }"
            >
              <template v-if="delta === 0n">Sin cambios</template>
              <template v-else
                >{{ hidden ? '' : delta > 0n ? '↑ ' : '↓ '
                }}{{ money(delta < 0n ? -delta : delta) }}</template
              >
            </p>
          </div>
          <SparklineChart
            v-if="sparkValues.length > 1"
            :values="sparkValues"
            :caption="`${formatWeekday(thirtyDays())} – hoy`"
            :caption-at="sparkAt"
            :label="trendLabel"
          />
          <p v-if="partial" class="muted small">
            No pudimos cargar todo el resumen.
            <button type="button" class="btn btn-ghost btn-small" @click="load(true)">
              Reintentar
            </button>
          </p>
        </section>
      </div>

      <section class="home-column home-recent" aria-labelledby="recent-title">
        <PendingBanner class="home-pending" />
        <div class="section-head">
          <h2 id="recent-title">Últimos movimientos</h2>
          <RouterLink
            v-if="frontData && frontData.total > 0"
            class="btn btn-ghost btn-small"
            :to="{ path: '/dashboard/transactions', query: { accountId: front.id } }"
            :aria-label="`Ver los ${frontData.total} movimientos de ${front.name}`"
            >{{ frontData.total > 1 ? `Ver los ${frontData.total}` : 'Ver' }}</RouterLink
          >
        </div>
        <p class="muted small home-recent-of">{{ front.name }}</p>
        <Transition name="recent" mode="out-in">
          <ul
            v-if="frontData && frontData.items.length"
            :key="front.id"
            class="movement-list"
            :aria-label="`Últimos movimientos de ${front.name}`"
          >
            <li v-for="movement in frontData.items" :key="movement.id">
              <MovementRow
                :movement="movement"
                :category="
                  movement.category_id ? categoryById.get(movement.category_id) : undefined
                "
                :accounts="accountById"
                without-account
                :hidden="hidden"
                @open="detail = movement"
              />
            </li>
          </ul>
          <p v-else-if="frontData" :key="`${front.id}-none`" class="card muted home-none">
            Aún no hay movimientos en esta cuenta.
          </p>
          <p v-else-if="frontFailed" key="failed" class="card muted home-none" role="alert">
            No pudimos cargar los movimientos.
            <button type="button" class="btn btn-ghost btn-small" @click="loadFront(front)">
              Reintentar
            </button>
          </p>
          <div v-else key="wait" class="skeleton-list" role="status" aria-label="Cargando">
            <div v-for="n in 4" :key="n" class="skeleton-row" aria-hidden="true">
              <span class="skeleton" style="width: 40px; height: 40px" />
              <span class="skeleton-lines">
                <span
                  class="skeleton"
                  :style="{ width: `${110 + (n % 3) * 40}px`, height: '14px' }"
                />
                <span
                  class="skeleton"
                  :style="{ width: `${70 + (n % 2) * 40}px`, height: '10px' }"
                />
              </span>
            </div>
          </div>
        </Transition>
      </section>
    </div>

    <MovementDetail
      :movement="detail"
      :category="detail?.category_id ? categoryById.get(detail.category_id) : undefined"
      :accounts="accountById"
      :can-write="canWrite"
      :workspace-id="workspace?.id ?? ''"
      :busy="busy"
      @close="detail = null"
      @correct="detail && correct(detail)"
      @repeat="detail && repeat(detail)"
      @cancel="detail && cancel(detail)"
      @restore="detail && restore(detail)"
      @filter="(query) => router.push({ path: '/dashboard/transactions', query })"
    />
  </section>
</template>
