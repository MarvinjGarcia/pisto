<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useHideBalances } from '../../../composables/useHideBalances'
import { useMovementDetail } from '../../../composables/useMovementDetail'
import { listAccounts, type Account } from '../../../lib/accounts'
import { listCategories, type Category } from '../../../lib/categories'
import { capitalized, monthName } from '../../../lib/dateRanges'
import { apiDate, startOfDay } from '../../../lib/format'
import { groupByDay } from '../../../lib/movementView'
import {
  dateBoundary,
  listMovements,
  type Movement,
  type MovementFilters as Query,
  type MovementPage,
} from '../../../lib/transactions'
import { useUiStore } from '../../../stores/ui'
import MovementDetail, { type ReceiptFilter } from '../../../components/MovementDetail.vue'
import DayCard from '../../../components/movements/DayCard.vue'
import FilterBar, {
  noFilters,
  type MovementFilterValues,
} from '../../../components/movements/FilterBar.vue'
import MovementTotals from '../../../components/movements/MovementTotals.vue'
import EmptyState from '../../../components/ui/EmptyState.vue'
import HideBalancesButton from '../../../components/ui/HideBalancesButton.vue'
import { useWorkspace } from '../workspace'

const workspace = useWorkspace()
const route = useRoute()
const router = useRouter()
const ui = useUiStore()
const abort = new AbortController()
const { hidden, amountsHidden } = useHideBalances()
/** Un total de movimientos delata lo mismo que sus importes: se tapa con cualquiera de las dos. */
const totalsHidden = computed(() => hidden.value || amountsHidden.value)
const { detail, busy, correct, repeat, cancel, restore } = useMovementDetail(
  () => workspace.value?.id,
)

const accounts = ref<Account[]>([])
const categories = ref<Category[]>([])
const items = ref<Movement[]>([])
const total = ref(0)
const summary = ref<MovementPage['summary']>([])
/** Cuánto va del mes: se dice cuando no hay filtros. */
const month = ref<Pick<MovementPage, 'total' | 'summary'> | null>(null)
const loading = ref(true)
/** Lo que se ve es de los filtros de antes: queda atenuado hasta que llegue lo nuevo. */
const stale = ref(false)
const loadingMore = ref(false)
const error = ref('')

const queryDraft = ref('')
const query = ref('')
const filters = ref<MovementFilterValues>({ ...noFilters })
let request = 0
let timer: ReturnType<typeof setTimeout> | undefined

const canWrite = computed(() => ['owner', 'admin', 'member'].includes(workspace.value?.role ?? ''))
const accountById = computed(() => new Map(accounts.value.map((a) => [a.id, a])))
const categoryById = computed(() => new Map(categories.value.map((c) => [c.id, c])))
const groups = computed(() => groupByDay(items.value))
const filtered = computed(() =>
  (Object.keys(noFilters) as (keyof MovementFilterValues)[]).some(
    (key) => filters.value[key] !== noFilters[key],
  ),
)
const filtering = computed(() => filtered.value || !!query.value)

const monthStart = () => {
  const today = startOfDay(new Date())
  return new Date(today.getFullYear(), today.getMonth(), 1)
}

function params(offset: number, limit?: number): Query {
  const { kind, accountId, categoryId, includeCancelled } = filters.value
  const from = dateBoundary(filters.value.from)
  const to = dateBoundary(filters.value.to, true)
  if (from && to && from >= to)
    throw new Error('La fecha inicial no puede ser posterior a la final.')
  return {
    offset,
    limit,
    kind: kind || undefined,
    accountId: accountId || undefined,
    categoryId: categoryId || undefined,
    from,
    to,
    includeCancelled,
    q: query.value || undefined,
  }
}

/** Las primeras páginas hasta tener `count` movimientos (la API da 100 como máximo cada vez). */
async function fetchFirst(ws: string, count: number) {
  let page = await listMovements(
    ws,
    params(0, count > 25 ? Math.min(count, 100) : undefined),
    abort.signal,
  )
  const all = [...page.items]
  while (page.items.length && all.length < Math.min(count, page.total)) {
    page = await listMovements(
      ws,
      params(all.length, Math.min(count - all.length, 100)),
      abort.signal,
    )
    all.push(...page.items)
  }
  return { ...page, items: all }
}

/** `silent`: actualización en segundo plano; si falla se conserva la lista que ya se ve. */
async function load(silent = false) {
  const ws = workspace.value?.id
  if (!ws) return
  const id = ++request
  loading.value = true
  loadingMore.value = false
  stale.value ||= !silent
  if (!silent) error.value = ''
  try {
    // Al actualizar se pide todo lo ya cargado, para que la lista no se acorte.
    const page = await fetchFirst(ws, silent ? items.value.length : 0)
    if (id !== request) return
    items.value = page.items
    total.value = page.total
    summary.value = page.summary
    error.value = ''
    stale.value = false
  } catch (cause) {
    if (abort.signal.aborted || id !== request) return
    if (silent && items.value.length && !stale.value) return
    // Los de los filtros anteriores no responden a lo que se pidió: se quitan.
    items.value = []
    total.value = 0
    summary.value = []
    stale.value = false
    error.value = cause instanceof Error ? cause.message : 'No pudimos cargar los movimientos.'
  } finally {
    if (id === request) loading.value = false
  }
}
async function loadMonth() {
  const ws = workspace.value?.id
  if (!ws) return
  try {
    month.value = await listMovements(
      ws,
      { limit: 1, from: dateBoundary(apiDate(monthStart())), includeCancelled: false },
      abort.signal,
    )
  } catch {
    /* La franja del mes es un añadido: sin ella la lista sigue funcionando. */
  }
}
async function loadMore() {
  const ws = workspace.value?.id
  if (!ws || loading.value || loadingMore.value || items.value.length >= total.value) return
  const id = request
  loadingMore.value = true
  try {
    const page = await listMovements(ws, params(items.value.length), abort.signal)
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
  const ws = workspace.value?.id
  if (!ws) return
  try {
    const [a, c] = await Promise.all([
      listAccounts(ws, abort.signal, 'all'),
      listCategories(ws, abort.signal, 'all'),
    ])
    accounts.value = a
    categories.value = c
  } catch {
    /* Los filtros quedan sin opciones; la lista sigue funcionando. */
  }
}

watch(queryDraft, () => {
  clearTimeout(timer)
  timer = setTimeout(applySearch, 350)
})
function applySearch() {
  clearTimeout(timer)
  const next = queryDraft.value.trim()
  if (next === query.value) return
  query.value = next
  void load()
}
function clearSearch() {
  queryDraft.value = ''
  applySearch()
}

// ------------------------------------------------------------------ los filtros y la dirección
/** Los filtros van en la dirección (volver atrás y recargar los conservan); lo buscado, no. */
const toQuery = (values: MovementFilterValues) => {
  const { includeCancelled, ...rest } = values
  return Object.fromEntries(
    Object.entries({ ...rest, cancelled: includeCancelled ? '1' : '' }).filter(([, v]) => v),
  )
}
function fromQuery(): MovementFilterValues {
  const text = (key: string) => {
    const value = route.query[key]
    return typeof value === 'string' ? value : ''
  }
  const day = (key: string) => (/^\d{4}-\d{2}-\d{2}$/.test(text(key)) ? text(key) : '')
  return {
    kind: ['expense', 'income', 'transfer'].includes(text('kind')) ? text('kind') : '',
    accountId: text('accountId'),
    categoryId: text('categoryId'),
    from: day('from'),
    to: day('to'),
    includeCancelled: text('cancelled') === '1',
  }
}
const same = (a: MovementFilterValues, b: MovementFilterValues) =>
  JSON.stringify(toQuery(a)) === JSON.stringify(toQuery(b))

function applyFilters(values: MovementFilterValues) {
  if (same(values, filters.value)) return
  filters.value = values
  void load()
  void router.replace({ query: toQuery(values) })
}
function clearAll() {
  clearTimeout(timer)
  queryDraft.value = ''
  const searched = !!query.value
  query.value = ''
  if (filtered.value) applyFilters({ ...noFilters })
  else if (searched) void load()
}
const onlyMonth = () =>
  applyFilters({
    ...noFilters,
    from: apiDate(monthStart()),
    to: apiDate(new Date()),
  })
/** Desde el recibo: solo los movimientos de esa cuenta o categoría. */
function onReceiptFilter(filter: ReceiptFilter) {
  detail.value = null
  clearTimeout(timer)
  queryDraft.value = ''
  query.value = ''
  applyFilters({ ...noFilters, ...filter })
}

const sentinel = ref<HTMLElement | null>(null)
let observer: IntersectionObserver | undefined
watch(sentinel, (element) => {
  observer?.disconnect()
  if (!element || typeof IntersectionObserver === 'undefined') return
  observer = new IntersectionObserver(
    (entries) => entries.some((entry) => entry.isIntersecting) && void loadMore(),
    { rootMargin: '600px' },
  )
  observer.observe(element)
})
onMounted(() => {
  filters.value = fromQuery()
  void loadLookups()
  void loadMonth()
  void load()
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
    void loadMonth()
    void loadLookups()
  },
)
watch(
  () => route.query,
  () => {
    const next = fromQuery()
    if (same(next, filters.value)) return
    filters.value = next
    void load()
  },
)
</script>

<template>
  <section class="page movements">
    <header class="page-head">
      <h1>Movimientos</h1>
      <HideBalancesButton />
    </header>

    <FilterBar
      v-model:search="queryDraft"
      :model-value="filters"
      :accounts="accounts"
      :categories="categories"
      @update:model-value="applyFilters"
      @submit="applySearch"
      @clear-search="clearSearch"
    />

    <div class="movements-grid">
      <aside class="movements-side">
        <MovementTotals
          v-if="filtering && !error"
          :class="{ 'is-stale': stale }"
          :count="total"
          :summary="summary"
          :currency="workspace?.base_currency ?? ''"
          :hidden="totalsHidden"
          @clear="clearAll"
        />
        <MovementTotals
          v-else-if="!filtering && month && (items.length || loading)"
          :title="capitalized(monthName(monthStart()))"
          :count="month.total"
          :summary="month.summary"
          :currency="workspace?.base_currency ?? ''"
          :hidden="totalsHidden"
          @month="onlyMonth"
        />
      </aside>

      <div class="movements-list">
        <div v-if="error" class="notice-error" role="alert">
          <p>{{ error }}</p>
          <button type="button" class="btn btn-outline btn-small" @click="load()">
            Reintentar
          </button>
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
              <span
                class="skeleton"
                :style="{ width: `${120 + (n % 3) * 40}px`, height: '14px' }"
              />
              <span class="skeleton" :style="{ width: `${80 + (n % 2) * 40}px`, height: '10px' }" />
            </span>
            <span class="skeleton" style="width: 70px; height: 14px" />
          </div>
        </div>

        <template v-else>
          <EmptyState
            v-if="!items.length && !error && query && !filtered"
            compact
            :title="`No encontramos movimientos con «${query}».`"
            message="Prueba con otra palabra: se busca en la nota, la categoría y la cuenta."
          >
            <button type="button" class="btn btn-outline" @click="clearSearch">
              Borrar búsqueda
            </button>
          </EmptyState>
          <EmptyState
            v-else-if="!items.length && !error && filtering"
            compact
            title="No hay movimientos para estos filtros."
            message="Prueba con otro tipo, cuenta o rango de fechas."
          >
            <button type="button" class="btn btn-outline" @click="clearAll">Quitar filtros</button>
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

          <div class="day-stack" :class="{ 'is-stale': stale }" :aria-busy="stale">
            <DayCard
              v-for="(group, index) in groups"
              :key="group.day.getTime()"
              :group="group"
              :complete="index < groups.length - 1 || items.length >= total"
              :categories="categoryById"
              :accounts="accountById"
              @open="(movement) => (detail = movement)"
            />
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
            <p v-else-if="items.length > 5" class="muted small">No hay más movimientos.</p>
          </div>
        </template>
      </div>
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
      @filter="onReceiptFilter"
    />
  </section>
</template>
