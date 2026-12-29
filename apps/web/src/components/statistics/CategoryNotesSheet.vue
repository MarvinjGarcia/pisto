<script setup lang="ts">
import { onUnmounted, ref, watch } from 'vue'
import type { Category } from '../../lib/categories'
import { getCategoryNotes, type CategoryNotes, type CategoryTotal } from '../../lib/statistics'
import CategoryDot from '../CategoryDot.vue'
import SideSheet from '../ui/SideSheet.vue'
import CategoryNotesList from './CategoryNotesList.vue'

// El detalle de una categoría en el período: nota por nota, y el salto a sus movimientos.
const props = defineProps<{
  row: CategoryTotal | null
  category?: Category
  workspaceId: string
  /** El rango y la cuenta que se están viendo. */
  filters: { from: string; to: string; accountId?: string }
  /** El rango en texto («1 dic – 29 dic»). */
  period: string
  money: (value: bigint) => string
}>()
const emit = defineEmits<{ close: []; movements: [row: CategoryTotal] }>()

const notes = ref<CategoryNotes | null>(null)
const error = ref('')
let abort: AbortController | undefined
/** La última que se abrió, para que no se vacíe mientras se cierra. */
const shown = ref<CategoryTotal | null>(null)

async function load() {
  const row = shown.value
  if (!row?.id) return
  abort?.abort()
  const mine = (abort = new AbortController())
  notes.value = null
  error.value = ''
  try {
    const { from, to, accountId } = props.filters
    const { kind, id: categoryId, currency } = row
    notes.value = await getCategoryNotes(
      props.workspaceId,
      { from, to, kind, categoryId, currency, accountId },
      mine.signal,
    )
  } catch (cause) {
    if (!mine.signal.aborted)
      error.value = cause instanceof Error ? cause.message : 'No pudimos cargar el detalle.'
  }
}
watch(
  () => props.row,
  (row) => {
    if (!row) return abort?.abort()
    shown.value = row
    void load()
  },
  { immediate: true },
)
onUnmounted(() => abort?.abort())
</script>

<template>
  <SideSheet
    :open="!!row"
    :title="shown?.name ?? ''"
    description="En qué se fue, según las notas de los movimientos."
    @update:open="(open) => !open && emit('close')"
  >
    <template v-if="shown">
      <div class="notes-head">
        <CategoryDot
          :icon="category?.icon"
          :color="category?.color"
          :name="category?.name"
          :size="48"
        />
        <p>
          <strong class="notes-amount tabular">{{ money(shown.amount) }}</strong>
          <span class="muted small">
            {{ period }} ·
            {{ shown.count === 1 ? '1 movimiento' : `${shown.count} movimientos` }}
          </span>
        </p>
      </div>
      <div v-if="error" class="notice-error" role="alert">
        <p>{{ error }}</p>
        <button type="button" class="btn btn-outline btn-small" @click="load">Reintentar</button>
      </div>
      <CategoryNotesList v-else-if="notes" :notes="notes" :color="category?.color" :money="money" />
      <div v-else class="skeleton-stack" role="status" aria-label="Cargando el detalle">
        <span v-for="n in 4" :key="n" class="skeleton" style="height: 40px" />
      </div>
      <button type="button" class="btn btn-primary btn-large" @click="emit('movements', shown)">
        {{ shown.count === 1 ? 'Ver el movimiento' : `Ver los ${shown.count} movimientos` }}
      </button>
    </template>
  </SideSheet>
</template>
