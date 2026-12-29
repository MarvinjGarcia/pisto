<script setup lang="ts">
import { computed, onUnmounted, ref, shallowRef, watch } from 'vue'
import { Archive, ArchiveRestore, ArrowLeft, Pencil } from '@lucide/vue'
import { useRouter } from 'vue-router'
import { useHideBalances } from '../../composables/useHideBalances'
import { useMovementDetail } from '../../composables/useMovementDetail'
import type { Account } from '../../lib/accounts'
import type { Category } from '../../lib/categories'
import { movementCount, type CategoryMonth } from '../../lib/categoryRules'
import { monthName } from '../../lib/dateRanges'
import { apiDate } from '../../lib/format'
import { formatAmount } from '../../lib/money'
import { groupByDay } from '../../lib/movementView'
import { getCategoryNotes, type CategoryNotes } from '../../lib/statistics'
import type { StatsRange } from '../../lib/statsPeriods'
import { listMovements, type Movement } from '../../lib/transactions'
import { useUiStore } from '../../stores/ui'
import CategoryDot from '../CategoryDot.vue'
import MovementDetail from '../MovementDetail.vue'
import DayCard from '../movements/DayCard.vue'
import CategoryNotesList from '../statistics/CategoryNotesList.vue'
import BalanceFigure from '../ui/BalanceFigure.vue'

// Una categoría por dentro: cuánto lleva este mes y si es más o menos que el pasado a estas alturas, en
// qué se fue y sus últimos movimientos. Al lado de la lista si hay ancho; si no, en su propia pantalla.
const props = defineProps<{
  workspaceId: string
  category: Category
  categories: Map<string, Category>
  accounts: Map<string, Account>
  month: CategoryMonth | null
  before: CategoryMonth | null
  monthFailed: boolean
  /** De este mes hasta hoy, y cómo se llama aquello con lo que se compara. */
  range: StatsRange
  phrase: string
  canWrite: boolean
  hidden: boolean
  busy: boolean
  alone?: boolean
}>()
const emit = defineEmits<{ edit: []; archive: []; restore: []; retry: [] }>()
const router = useRouter()
const ui = useUiStore()
const recent = 5

const income = computed(() => props.category.kind === 'income')
const name = computed(() => monthName(props.range.from))
const rows = computed(() => props.month?.of(props.category.id, props.category.kind) ?? [])
const main = computed(() => ({
  amount: rows.value[0]?.amount ?? 0n,
  currency: rows.value[0]?.currency ?? props.month?.currency ?? '',
}))
const count = computed(() => rows.value.reduce((sum, row) => sum + row.count, 0))
const others = computed(() =>
  props.hidden
    ? ''
    : rows.value
        .slice(1)
        .map((row) => formatAmount(row.amount, row.currency))
        .join(' y '),
)
/** «L 310.00 más que al 28 de noviembre»; nada si no hay con qué comparar. */
const change = computed(() => {
  if (!props.before || props.hidden) return ''
  const { amount, currency } = main.value
  const then =
    props.before.of(props.category.id, props.category.kind).find((r) => r.currency === currency)
      ?.amount ?? 0n
  if (!then) return amount ? `Nada ${props.phrase} para comparar` : ''
  const diff = amount - then
  if (!diff) return `Igual que ${props.phrase}`
  return `${formatAmount(diff < 0n ? -diff : diff, currency)} ${diff > 0n ? 'más' : 'menos'} que ${props.phrase}`
})
const { amountsHidden } = useHideBalances()
const money = (value: bigint) =>
  props.hidden || amountsHidden.value ? '••••' : formatAmount(value, main.value.currency)

// ------------------------------------------------------------------ en qué, y los últimos
const notes = shallowRef<CategoryNotes | null>(null)
const notesFailed = ref(false)
const items = shallowRef<Movement[] | null>(null)
const total = ref(0)
const failed = ref(false)
let notesAbort = new AbortController()
let abort = new AbortController()

async function loadNotes() {
  notesAbort.abort()
  const { signal } = (notesAbort = new AbortController())
  notesFailed.value = false
  if (!count.value) {
    notes.value = null
    return
  }
  try {
    const loaded = await getCategoryNotes(
      props.workspaceId,
      {
        from: apiDate(props.range.from),
        to: apiDate(props.range.to),
        kind: props.category.kind,
        categoryId: props.category.id,
        currency: main.value.currency,
      },
      signal,
    )
    if (!signal.aborted) notes.value = loaded
  } catch {
    if (!signal.aborted) notesFailed.value = !notes.value
  }
}
async function loadMovements() {
  abort.abort()
  const { signal } = (abort = new AbortController())
  failed.value = false
  try {
    const page = await listMovements(
      props.workspaceId,
      { limit: recent, categoryId: props.category.id, includeCancelled: false },
      signal,
    )
    if (signal.aborted) return
    items.value = page.items
    total.value = page.total
  } catch {
    if (!signal.aborted) failed.value = !items.value
  }
}
watch(() => [props.month, props.category.id], loadNotes, { immediate: true })
watch(() => [props.category.id, ui.dataVersion], loadMovements, { immediate: true })
onUnmounted(() => {
  abort.abort()
  notesAbort.abort()
})

const days = computed(() => groupByDay(items.value ?? []))
const complete = (index: number) =>
  index < days.value.length - 1 || (items.value?.length ?? 0) >= total.value
const movements = computed(() => ({
  path: '/dashboard/transactions',
  query: { kind: props.category.kind, categoryId: props.category.id },
}))
const {
  detail,
  busy: movementBusy,
  correct,
  repeat,
  cancel,
  restore,
} = useMovementDetail(() => props.workspaceId)
</script>

<template>
  <section class="detail" :aria-label="category.name">
    <header class="detail-head">
      <RouterLink
        v-if="alone"
        to="/dashboard/categories"
        class="icon-button"
        aria-label="Categorías"
      >
        <ArrowLeft :size="22" aria-hidden="true" />
      </RouterLink>
      <p class="muted">Categoría de {{ income ? 'ingresos' : 'gastos' }}</p>
      <button
        v-if="canWrite && !category.archived_at"
        type="button"
        class="btn btn-outline btn-small"
        :disabled="busy"
        @click="emit('edit')"
      >
        <Pencil :size="16" aria-hidden="true" /> Editar
      </button>
    </header>

    <div class="category-title" :class="{ 'is-archived': category.archived_at }">
      <CategoryDot :icon="category.icon" :color="category.color" :name="category.name" :size="52" />
      <component :is="alone ? 'h1' : 'h2'" tabindex="-1">{{ category.name }}</component>
    </div>
    <div v-if="category.archived_at" class="detail-archived">
      <span class="pill">Archivada</span>
      <button
        v-if="canWrite"
        type="button"
        class="btn btn-primary btn-small"
        :disabled="busy"
        @click="emit('restore')"
      >
        <ArchiveRestore :size="17" aria-hidden="true" /> Restaurar categoría
      </button>
    </div>

    <div v-if="month" class="total-block">
      <BalanceFigure
        :minor="main.amount"
        :currency="main.currency"
        :hidden="hidden"
        :label="income ? 'Ingresado' : 'Gastado'"
      />
      <p class="muted">
        <template v-if="count">En {{ name }} · {{ movementCount(count) }}</template>
        <template v-else-if="income">En {{ name }} no ha entrado nada aquí.</template>
        <template v-else>En {{ name }} no has gastado nada aquí.</template>
      </p>
      <p v-if="others" class="muted tabular">Además, {{ others }}</p>
      <p v-if="change" class="tabular">{{ change }}</p>
    </div>
    <p v-else-if="monthFailed" class="muted" role="alert">
      No pudimos cargar lo de este mes.
      <button type="button" class="link-button" @click="emit('retry')">Reintentar</button>
    </p>
    <span v-else class="skeleton" style="width: 190px; height: 42px" aria-hidden="true" />

    <section v-if="count && (notes || notesFailed)" class="card">
      <component :is="alone ? 'h2' : 'h3'" class="detail-title">
        {{ income ? 'De dónde' : 'En qué' }}
      </component>
      <p v-if="notesFailed" class="muted" role="alert">
        No pudimos cargar el detalle.
        <button type="button" class="link-button" @click="loadNotes">Reintentar</button>
      </p>
      <CategoryNotesList
        v-else-if="notes"
        :notes="notes"
        :color="category.color"
        :money="money"
        :most="5"
      />
    </section>

    <component :is="alone ? 'h2' : 'h3'" class="detail-title">Últimos movimientos</component>
    <p v-if="failed" class="muted" role="alert">
      No pudimos cargar los movimientos.
      <button type="button" class="link-button" @click="loadMovements">Reintentar</button>
    </p>
    <div v-else-if="!items" class="skeleton-list" role="status" aria-label="Cargando movimientos">
      <div v-for="n in 3" :key="n" class="skeleton-row" aria-hidden="true">
        <span class="skeleton" style="width: 40px; height: 40px" />
        <span class="skeleton-lines">
          <span class="skeleton" :style="{ width: `${90 + n * 20}px`, height: '14px' }" />
        </span>
        <span class="skeleton" style="width: 72px; height: 14px" />
      </div>
    </div>
    <p v-else-if="!items.length" class="muted">Esta categoría aún no tiene movimientos.</p>
    <template v-else>
      <div class="day-stack">
        <DayCard
          v-for="(group, index) in days"
          :key="group.day.getTime()"
          :group="group"
          :complete="complete(index)"
          :categories="categories"
          :accounts="accounts"
          :hidden="hidden"
          @open="(movement) => (detail = movement)"
        />
      </div>
      <RouterLink v-if="total > items.length" class="btn btn-outline" :to="movements"
        >Ver los {{ total }} movimientos</RouterLink
      >
    </template>

    <button
      v-if="canWrite && !category.archived_at"
      type="button"
      class="btn btn-ghost detail-quiet"
      :disabled="busy"
      @click="emit('archive')"
    >
      <Archive :size="18" aria-hidden="true" /> Archivar categoría
    </button>

    <MovementDetail
      :movement="detail"
      :category="category"
      :accounts="accounts"
      :can-write="canWrite"
      :workspace-id="workspaceId"
      :busy="movementBusy"
      @close="detail = null"
      @correct="detail && correct(detail)"
      @repeat="detail && repeat(detail)"
      @cancel="detail && cancel(detail)"
      @restore="detail && restore(detail)"
      @filter="(query) => router.push({ path: '/dashboard/transactions', query })"
    />
  </section>
</template>
