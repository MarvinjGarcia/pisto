<script lang="ts">
export interface MovementFilterValues {
  kind: string
  accountId: string
  categoryId: string
  from: string
  to: string
  includeCancelled: boolean
}
export const noFilters: MovementFilterValues = {
  kind: '',
  accountId: '',
  categoryId: '',
  from: '',
  to: '',
  includeCancelled: false,
}
</script>

<script setup lang="ts">
import { computed, nextTick, ref, watch, type ComponentPublicInstance } from 'vue'
import { Search, X } from '@lucide/vue'
import type { Account } from '../../lib/accounts'
import type { Category } from '../../lib/categories'
import { quickRanges, rangeLabel } from '../../lib/dateRanges'
import AccountMark from '../AccountMark.vue'
import CategoryDot from '../CategoryDot.vue'
import FilterMenu, { type FilterOption } from './FilterMenu.vue'
import RangeDialog from './RangeDialog.vue'

// La búsqueda y los filtros en una sola fila que se desliza. Los puestos van delante, para verlos sin
// deslizar, y cada uno viaja a su nuevo sitio.
const props = defineProps<{ accounts: Account[]; categories: Category[] }>()
const values = defineModel<MovementFilterValues>({ required: true })
const search = defineModel<string>('search', { required: true })
const emit = defineEmits<{ submit: []; clearSearch: [] }>()

const set = (changes: Partial<MovementFilterValues>) =>
  (values.value = { ...values.value, ...changes })

const kinds: FilterOption[] = [
  { value: '', label: 'Todos' },
  { value: 'expense', label: 'Gastos' },
  { value: 'income', label: 'Ingresos' },
  { value: 'transfer', label: 'Transferencias' },
]
const other = 'other'
const ranges = computed(() => quickRanges())
const dates = computed<FilterOption[]>(() => [
  { value: '', label: 'Todas las fechas' },
  ...ranges.value.map(({ label }) => ({ value: label, label })),
  { value: other, label: 'Otro rango…' },
])
const rangeOpen = ref(false)
const range = computed({
  get: () => {
    const { from, to } = values.value
    if (!from && !to) return ''
    return ranges.value.find((r) => r.from === from && r.to === to)?.label ?? other
  },
  set: (value) => {
    if (value === other) {
      rangeOpen.value = true
      return
    }
    const quick = ranges.value.find((r) => r.label === value)
    set({ from: quick?.from ?? '', to: quick?.to ?? '' })
  },
})
const accountOptions = computed<FilterOption[]>(() => [
  { value: '', label: 'Todas las cuentas' },
  ...[...props.accounts]
    .sort((a, b) => Number(!!a.archived_at) - Number(!!b.archived_at))
    .map((a) => ({
      value: a.id,
      label: a.name,
      group: a.archived_at ? 'Archivadas' : undefined,
    })),
])
const categoryOptions = computed<FilterOption[]>(() => [
  { value: '', label: 'Todas las categorías' },
  ...(['expense', 'income'] as const)
    .filter((kind) => !values.value.kind || values.value.kind === kind)
    .flatMap((kind) =>
      props.categories
        .filter((c) => c.kind === kind)
        .sort((a, b) => a.name.localeCompare(b.name, 'es', { sensitivity: 'base' }))
        .map((c) => ({
          value: c.id,
          label: c.archived_at ? `${c.name} (archivada)` : c.name,
          group: kind === 'income' ? 'Ingresos' : 'Gastos',
        })),
    ),
])
const account = (id: string) => props.accounts.find((a) => a.id === id)
const category = (id: string) => props.categories.find((c) => c.id === id)

function setKind(kind: string) {
  // Una categoría es de un tipo: al cambiarlo, la que ya no puede coincidir se quita.
  const chosen = category(values.value.categoryId)
  set({ kind, ...(kind && chosen && chosen.kind !== kind ? { categoryId: '' } : {}) })
}

type Key = 'kind' | 'date' | 'account' | 'category' | 'cancelled'
const active = computed<Record<Key, boolean>>(() => ({
  kind: !!values.value.kind,
  date: !!values.value.from || !!values.value.to,
  account: !!values.value.accountId,
  category: !!values.value.categoryId,
  cancelled: values.value.includeCancelled,
}))
const order = computed(() => {
  const keys: Key[] = ['kind', 'date', 'account', 'category', 'cancelled']
  return [...keys.filter((k) => active.value[k]), ...keys.filter((k) => !active.value[k])]
})
// Al poner un filtro la fila vuelve al principio, donde está el que se acaba de poner.
const track = ref<ComponentPublicInstance | null>(null)
watch(order, () => {
  // Después de que el menú se cierre y devuelva el foco, que también mueve la fila.
  setTimeout(() => {
    const element = track.value?.$el as HTMLElement | undefined
    element?.scrollTo?.({ left: 0, behavior: 'smooth' })
  }, 180)
})

// En pantallas anchas el campo está siempre a la vista; en el teléfono sale al tocar la lupa.
const wide = typeof window !== 'undefined' && !!window.matchMedia?.('(min-width: 900px)').matches
const searching = ref(wide || !!search.value)
const input = ref<HTMLInputElement | null>(null)
async function openSearch() {
  searching.value = true
  await nextTick()
  input.value?.focus()
}
function closeSearch() {
  emit('clearSearch')
  if (wide) input.value?.focus()
  else searching.value = false
}
</script>

<template>
  <div
    class="filter-bar"
    :class="{ 'is-searching': searching }"
    role="group"
    aria-label="Buscar y filtrar"
  >
    <Transition name="search-grow">
      <div v-if="searching" class="search-field filter-search">
        <Search :size="18" aria-hidden="true" />
        <label class="visually-hidden" for="movement-search">Buscar movimientos</label>
        <input
          id="movement-search"
          ref="input"
          v-model="search"
          type="search"
          placeholder="Nota, categoría o cuenta"
          autocomplete="off"
          @keydown.enter.prevent="emit('submit')"
          @keydown.esc="closeSearch"
        />
        <button
          v-if="search || !wide"
          type="button"
          class="icon-button small"
          :aria-label="search ? 'Borrar búsqueda' : 'Cerrar búsqueda'"
          @click="closeSearch"
        >
          <X :size="16" aria-hidden="true" />
        </button>
      </div>
      <button
        v-else
        type="button"
        class="filter-search-open"
        aria-label="Buscar movimientos"
        @click="openSearch"
      >
        <Search :size="18" aria-hidden="true" />
      </button>
    </Transition>
    <TransitionGroup ref="track" name="filter" tag="div" class="filter-track">
      <template v-for="key in order" :key="key">
        <FilterMenu
          v-if="key === 'kind'"
          name="Tipo"
          :model-value="values.kind"
          :current="values.kind ? kinds.find((k) => k.value === values.kind)!.label : ''"
          :options="kinds"
          @update:model-value="setKind"
        />
        <FilterMenu
          v-else-if="key === 'date'"
          v-model="range"
          name="Fecha"
          :current="active.date ? rangeLabel(values.from, values.to) : ''"
          :options="dates"
        />
        <FilterMenu
          v-else-if="key === 'account'"
          name="Cuenta"
          :model-value="values.accountId"
          :current="values.accountId ? (account(values.accountId)?.name ?? 'Una cuenta') : ''"
          :options="accountOptions"
          @update:model-value="(accountId) => set({ accountId })"
        >
          <template #option="{ option }">
            <AccountMark v-if="option.value" :account="account(option.value)" />
          </template>
        </FilterMenu>
        <FilterMenu
          v-else-if="key === 'category'"
          name="Categoría"
          :model-value="values.categoryId"
          :current="values.categoryId ? (category(values.categoryId)?.name ?? 'Una categoría') : ''"
          :options="categoryOptions"
          @update:model-value="(categoryId) => set({ categoryId })"
        >
          <template #option="{ option }">
            <CategoryDot
              v-if="option.value"
              :icon="category(option.value)?.icon"
              :color="category(option.value)?.color"
              :name="category(option.value)?.name"
              :size="26"
            />
          </template>
        </FilterMenu>
        <button
          v-else
          type="button"
          class="filter-chip filter-toggle"
          :class="{ 'is-set': values.includeCancelled }"
          :aria-pressed="values.includeCancelled"
          title="Ver también los movimientos anulados"
          @click="set({ includeCancelled: !values.includeCancelled })"
        >
          Anulados <X v-if="values.includeCancelled" :size="15" aria-hidden="true" />
        </button>
      </template>
    </TransitionGroup>
    <RangeDialog v-model:open="rangeOpen" :from="values.from" :to="values.to" @apply="set" />
  </div>
</template>
