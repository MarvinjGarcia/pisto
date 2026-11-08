<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { Search, X } from '@lucide/vue'
import { useRoute } from 'vue-router'
import { useHideBalances } from '../../../composables/useHideBalances'
import { listAccounts, type Account } from '../../../lib/accounts'
import { listCategories, type Category } from '../../../lib/categories'
import { dayLabel } from '../../../lib/format'
import { formatAmount } from '../../../lib/money'
import { formatNet, groupByDay } from '../../../lib/movementView'
import {
  cancelMovement,
  dateBoundary,
  listMovements,
  restoreMovement,
  type Movement,
  type MovementFilters as Query,
  type MovementPage,
} from '../../../lib/transactions'
import { useConfirm } from '../../../stores/confirm'
import { useToastStore } from '../../../stores/toasts'
import { useUiStore } from '../../../stores/ui'
import MovementDetail from '../../../components/MovementDetail.vue'
import MovementFilters, { type FilterValues } from '../../../components/MovementFilters.vue'
import MovementRow from '../../../components/MovementRow.vue'
import EmptyState from '../../../components/ui/EmptyState.vue'
import { useWorkspace } from '../workspace'

const workspace = useWorkspace()
const route = useRoute()
const ui = useUiStore()
const toasts = useToastStore()
const confirm = useConfirm()
const abort = new AbortController()
const { hidden } = useHideBalances()

const accounts = ref<Account[]>([])
const categories = ref<Category[]>([])
const items = ref<Movement[]>([])
const total = ref(0)
const summary = ref<MovementPage['summary']>([])
const loading = ref(true)
const loadingMore = ref(false)
const error = ref('')

const kind = ref('')
const queryDraft = ref('')
const query = ref('')
const filters = ref<FilterValues>({
  accountId: '',
  categoryId: '',
  from: '',
  to: '',
  includeCancelled: false,
})
const filtersOpen = ref(false)
const detail = ref<Movement | null>(null)
const busy = ref(false)
let request = 0
let timer: ReturnType<typeof setTimeout> | undefined

const canWrite = computed(() => ['owner', 'admin', 'member'].includes(workspace.value?.role ?? ''))
const categoryById = computed(() => new Map(categories.value.map((c) => [c.id, c])))
const groups = computed(() => groupByDay(items.value))
const balances = computed(() => {
  const selected = accounts.value.find((account) => account.id === filters.value.accountId)
  const relevant = selected ? [selected] : accounts.value.filter((account) => account.include_in_total && !account.archived_at)
  const sums = new Map<string, bigint>()
  for (const account of relevant)
    sums.set(account.currency, (sums.get(account.currency) ?? 0n) + BigInt(account.balance_minor))
  return [...sums].map(([currency, amount]) => ({ currency, amount }))
})
const balanceTitle = computed(() =>
  accounts.value.find((account) => account.id === filters.value.accountId)?.name ?? 'Saldo total',
)
const activeFilters = computed(
  () =>
    (filters.value.accountId ? 1 : 0) +
    (filters.value.categoryId ? 1 : 0) +
    (filters.value.from ? 1 : 0) +
    (filters.value.to ? 1 : 0) +
    (filters.value.includeCancelled ? 1 : 0),
)
const filtering = computed(() => activeFilters.value > 0 || !!kind.value || !!query.value)
const kinds = [
  ['', 'Todos'],
  ['expense', 'Gastos'],
  ['income', 'Ingresos'],
  ['transfer', 'Transferencias'],
] as const

function params(offset: number, limit?: number): Query {
  const from = dateBoundary(filters.value.from)
  const to = dateBoundary(filters.value.to, true)
  if (from && to && from >= to)
    throw new Error('La fecha inicial no puede ser posterior a la final.')
  return {
    offset,
    limit,
    kind: kind.value || undefined,
    accountId: filters.value.accountId || undefined,
    categoryId: filters.value.categoryId || undefined,
    from,
    to,
    includeCancelled: filters.value.includeCancelled,
    q: query.value || undefined,
  }
}

/** `silent`: actualización en segundo plano; si falla se conserva la lista que ya se ve. */
async function load(silent = false) {
  if (!workspace.value) return
  const id = ++request
  loading.value = true
  loadingMore.value = false
  if (!silent) error.value = ''
  try {
    // Al actualizar se pide lo ya cargado (hasta 100) para que la lista no se acorte.
    const limit = silent && items.value.length > 25 ? Math.min(items.value.length, 100) : undefined
    const page = await listMovements(workspace.value.id, params(0, limit), abort.signal)
    if (id !== request) return
    items.value = page.items
    total.value = page.total
    summary.value = page.summary
    error.value = ''
  } catch (cause) {
    if (!abort.signal.aborted && id === request && !(silent && items.value.length))
      error.value = cause instanceof Error ? cause.message : 'No pudimos cargar los movimientos.'
  } finally {
    if (id === request) loading.value = false
  }
}
async function loadMore() {
  if (!workspace.value || loading.value || loadingMore.value || items.value.length >= total.value)
    return
  const id = request
  loadingMore.value = true
  try {
    const page = await listMovements(workspace.value.id, params(items.value.length), abort.signal)
    if (id !== request) return
    items.value = [...items.value, ...page.items]
    // Una página vacía con un total mayor es una carrera: se deja de pedir.
    total.value = page.items.length ? page.total : items.value.length
  } catch (cause) {
    if (!abort.signal.aborted && id === request)
      error.value = cause instanceof Error ? cause.message : 'No pudimos cargar más movimientos.'
  } finally {
    if (id === request) loadingMore.value = false
  }
}

async function loadLookups() {
  if (!workspace.value) return
  try {
    const [a, c] = await Promise.all([
      listAccounts(workspace.value.id, abort.signal, 'all'),
      listCategories(workspace.value.id, abort.signal, 'all'),
    ])
    accounts.value = a
    categories.value = c
  } catch {
    /* Los filtros quedan sin opciones; la lista sigue funcionando. */
  }
}

function setKind(value: string) {
  kind.value = value
  void load()
}
function onSearch() {
  clearTimeout(timer)
  timer = setTimeout(applySearch, 350)
}
function applySearch() {
  clearTimeout(timer)
  const next = queryDraft.value.trim()
  if (next === query.value) return
  query.value = next
  void load()
}
function clearSearch() {
  clearTimeout(timer)
  queryDraft.value = ''
  query.value = ''
  void load()
}
function applyFilters(values: FilterValues) {
  filters.value = values
  void load()
}
function clearAll() {
  clearTimeout(timer)
  queryDraft.value = ''
  query.value = ''
  kind.value = ''
  filters.value = { accountId: '', categoryId: '', from: '', to: '', includeCancelled: false }
  void load()
}

function correct(movement: Movement) {
  detail.value = null
  ui.openMovementSheet(movement)
}
async function cancel(movement: Movement) {
  if (busy.value) return
  const ok = await confirm({
    title: 'Anular movimiento',
    message:
      'Se revertirá su efecto en los saldos. El registro permanecerá en el historial y podrás restaurarlo.',
    confirmLabel: 'Anular',
    tone: 'danger',
  })
  if (!ok) return
  busy.value = true
  try {
    await cancelMovement(workspace.value!.id, movement.id, abort.signal)
    detail.value = null
    toasts.info('Movimiento anulado.', {
      actionLabel: 'Deshacer',
      onAction: () => void restore(movement),
    })
  } catch (cause) {
    toasts.error(cause instanceof Error ? cause.message : 'No pudimos anular el movimiento.')
  } finally {
    busy.value = false
    ui.notifyChanged()
  }
}
async function restore(movement: Movement) {
  if (busy.value) return
  busy.value = true
  try {
    await restoreMovement(workspace.value!.id, movement.id, abort.signal)
    detail.value = null
    toasts.info('Movimiento restaurado.')
  } catch (cause) {
    toasts.error(
      cause instanceof Error
        ? cause.message
        : 'No pudimos restaurar el movimiento. Revisa la lista antes de reintentar.',
    )
  } finally {
    busy.value = false
    ui.notifyChanged()
  }
}

/** Filtros que llegan en la dirección (por ejemplo, al tocar una categoría en Estadísticas). */
function applyPreset() {
  const q = route.query
  const text = (key: string) => (typeof q[key] === 'string' ? (q[key] as string) : '')
  if (!['kind', 'accountId', 'categoryId', 'from', 'to'].some((key) => text(key))) return false
  kind.value = ['expense', 'income', 'transfer'].includes(text('kind')) ? text('kind') : ''
  filters.value = {
    accountId: text('accountId'),
    categoryId: text('categoryId'),
    from: text('from'),
    to: text('to'),
    includeCancelled: false,
  }
  return true
}

const sentinel = ref<HTMLElement | null>(null)
let observer: IntersectionObserver | undefined
onMounted(async () => {
  applyPreset()
  void loadLookups()
  await load()
  if (typeof IntersectionObserver !== 'undefined' && sentinel.value) {
    observer = new IntersectionObserver(
      (entries) => entries[0]?.isIntersecting && void loadMore(),
      {
        rootMargin: '400px',
      },
    )
    observer.observe(sentinel.value)
  }
})
onUnmounted(() => {
  abort.abort()
  clearTimeout(timer)
  observer?.disconnect()
})
watch(
  () => ui.dataVersion,
  () => {
    void load(true)
    void loadLookups()
  },
)
watch(
  () => route.query,
  () => {
    if (applyPreset()) void load()
  },
)
</script>

<template>
  <section class="page">
    <header class="page-head">
      <h1>Movimientos</h1>
    </header>

    <div class="search-field wide">
      <Search :size="18" aria-hidden="true" />
      <label class="visually-hidden" for="movement-search">Buscar movimientos</label>
      <input
        id="movement-search"
        v-model="queryDraft"
        type="search"
        placeholder="Buscar por nota, categoría o cuenta"
        autocomplete="off"
        @input="onSearch"
        @keydown.enter.prevent="applySearch"
      />
      <button
        v-if="queryDraft"
        type="button"
        class="icon-button small"
        aria-label="Borrar búsqueda"
        @click="clearSearch"
      >
        <X :size="16" aria-hidden="true" />
      </button>
    </div>

    <div class="chip-row filter-row" role="group" aria-label="Filtros">
      <button
        type="button"
        class="chip"
        :class="{ 'is-selected': activeFilters > 0 }"
        @click="filtersOpen = true"
      >
        {{ activeFilters ? `Filtros · ${activeFilters}` : 'Filtros' }}
      </button>
      <button
        v-for="option in kinds"
        :key="option[0]"
        type="button"
        class="chip"
        :class="{ 'is-selected': kind === option[0] }"
        :aria-pressed="kind === option[0]"
        @click="setKind(option[0])"
      >
        {{ option[1] }}
      </button>
    </div>

    <div v-if="balances.length" class="totals" aria-label="Saldo de cuentas">
      <p v-for="row in balances" :key="row.currency" class="tabular">
        <span>{{ balanceTitle }} · {{ row.currency }}</span>
        <strong>{{ hidden ? '••••' : formatAmount(row.amount, row.currency) }}</strong>
      </p>
    </div>

    <div v-if="summary.length" class="totals">
      <p v-for="row in summary" :key="row.currency">
        <span class="is-income tabular"
          >Ingresos {{ formatAmount(row.income_minor, row.currency) }}</span
        >
        <span class="tabular">Gastos {{ formatAmount(row.expense_minor, row.currency) }}</span>
      </p>
      <p class="muted small">
        Totales de movimientos activos filtrados; excluyen apertura y transferencias.
      </p>
    </div>

    <div v-if="error" class="notice-error" role="alert">
      <p>{{ error }}</p>
      <button type="button" class="btn btn-outline btn-small" @click="load()">Reintentar</button>
    </div>

    <div
      v-if="loading && !items.length"
      class="skeleton-list"
      role="status"
      aria-label="Cargando movimientos"
    >
      <div v-for="n in 6" :key="n" class="skeleton-row" aria-hidden="true">
        <span class="skeleton" style="width: 40px; height: 40px" />
        <span class="skeleton-lines">
          <span class="skeleton" :style="{ width: `${120 + (n % 3) * 40}px`, height: '14px' }" />
          <span class="skeleton" :style="{ width: `${80 + (n % 2) * 40}px`, height: '10px' }" />
        </span>
        <span class="skeleton" style="width: 70px; height: 14px" />
      </div>
    </div>

    <template v-else>
      <EmptyState
        v-if="!items.length && !error && query && !activeFilters && !kind"
        compact
        :title="`No encontramos movimientos con «${query}».`"
        message="Prueba con otra palabra: se busca en la nota, la categoría y la cuenta."
      >
        <button type="button" class="btn btn-outline" @click="clearSearch">Borrar búsqueda</button>
      </EmptyState>
      <EmptyState
        v-else-if="!items.length && !error && filtering"
        compact
        title="No hay movimientos para estos filtros."
        message="Prueba con otro tipo, cuenta o rango de fechas."
      >
        <button type="button" class="btn btn-outline" @click="clearAll">Limpiar filtros</button>
      </EmptyState>
      <EmptyState
        v-else-if="!items.length && !error"
        title="Aún no hay movimientos"
        :message="
          canWrite
            ? 'Registra tu primer gasto o ingreso. Aquí aparecerán agrupados por día.'
            : 'Cuando alguien registre movimientos en este espacio, aparecerán aquí agrupados por día.'
        "
      >
        <button
          v-if="canWrite"
          type="button"
          class="btn btn-primary"
          @click="ui.openMovementSheet()"
        >
          Registrar mi primer movimiento
        </button>
      </EmptyState>

      <div v-for="group in groups" :key="group.day.getTime()" class="day-group">
        <h2 class="day-head">
          <span>{{ dayLabel(group.day) }}</span>
          <span class="tabular muted">{{ formatNet(group.net) }}</span>
        </h2>
        <ul class="movement-list">
          <li v-for="movement in group.items" :key="movement.id">
            <MovementRow
              :movement="movement"
              :category="movement.category_id ? categoryById.get(movement.category_id) : undefined"
              @open="detail = movement"
            />
          </li>
        </ul>
      </div>

      <div ref="sentinel" class="list-foot">
        <button
          v-if="items.length < total"
          type="button"
          class="btn btn-outline"
          :disabled="loadingMore"
          @click="loadMore"
        >
          {{ loadingMore ? 'Cargando…' : `Cargar más (${total - items.length})` }}
        </button>
        <p v-else-if="items.length" class="muted small">
          {{ total === 1 ? 'Un movimiento en total' : `${total} movimientos en total` }}
        </p>
      </div>
    </template>

    <MovementFilters
      v-model:open="filtersOpen"
      :accounts="accounts"
      :categories="categories"
      :values="filters"
      @apply="applyFilters"
    />
    <MovementDetail
      :movement="detail"
      :category="detail?.category_id ? categoryById.get(detail.category_id) : undefined"
      :can-write="canWrite"
      :workspace-id="workspace?.id ?? ''"
      :busy="busy"
      @close="detail = null"
      @correct="detail && correct(detail)"
      @cancel="detail && cancel(detail)"
      @restore="detail && restore(detail)"
    />
  </section>
</template>
