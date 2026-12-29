<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { ChevronDown, RotateCw } from '@lucide/vue'
import { useApply } from '../../composables/useApply'
import { updateCategory, type Category } from '../../lib/categories'
import { categoryIcon, genericCategoryIcon } from '../../lib/categoryIcons'
import {
  categoryPalette,
  defaultCategoryColor,
  isHexColor,
  paletteName,
} from '../../lib/categoryPalette'
import { suggestCategory } from '../../lib/categorySuggestions'
import CategoryDot from '../CategoryDot.vue'
import ApplyFoot from '../ui/ApplyFoot.vue'
import ColorSwatches from '../ui/ColorSwatches.vue'
import SideSheet from '../ui/SideSheet.vue'
import IconChoices from './IconChoices.vue'

// Poner icono y color a las categorías que siguen con el genérico. Los propone según su nombre; tocar una
// deja cambiarlos ahí mismo, y nada se guarda hasta «Aplicar».
const props = defineProps<{
  open: boolean
  workspaceId: string
  categories: Category[]
}>()
const emit = defineEmits<{
  'update:open': [value: boolean]
  saved: [category: Category]
  done: [applied: number]
}>()

interface Row {
  category: Category
  proposed: boolean
  icon: string
  color: string
  selected: boolean
  failed: boolean
}
const rows = ref<Row[]>([])
/** La que se está cambiando. */
const editing = ref('')
const { applying, progress, error, reset, apply } = useApply<Row>(
  async (row, signal) => {
    const { id, name } = row.category
    const { icon, color } = row
    const saved = await updateCategory(props.workspaceId, id, { name, icon, color }, signal)
    rows.value = rows.value.filter((other) => other.category.id !== id)
    emit('saved', saved)
  },
  (count) =>
    `${count} ${count === 1 ? 'categoría no se pudo actualizar' : 'categorías no se pudieron actualizar'}`,
)

watch(
  () => props.open,
  (open) => {
    if (!open) return
    reset()
    editing.value = ''
    rows.value = props.categories.map((category) => {
      const guess = suggestCategory(category.name, category.kind)
      return {
        category,
        proposed: !!guess,
        icon: guess?.icon ?? genericCategoryIcon,
        color: guess?.color ?? (isHexColor(category.color) ? category.color : defaultCategoryColor),
        selected: !!guess,
        failed: false,
      }
    })
  },
  { immediate: true },
)
const decided = (row: Row) => row.icon !== genericCategoryIcon
const groups = computed(() =>
  [
    { title: 'Con propuesta', hint: '', rows: rows.value.filter((row) => row.proposed) },
    {
      title: 'Sin propuesta',
      hint: 'No reconocimos estos nombres. Elige un icono o déjalos como están.',
      rows: rows.value.filter((row) => !row.proposed),
    },
  ].filter((group) => group.rows.length),
)
const chosen = computed(() => rows.value.filter((row) => row.selected))
const caption = (row: Row) =>
  row.failed
    ? 'No pudimos guardarla. Tócala para reintentar.'
    : decided(row)
      ? `${categoryIcon(row.icon).label} · ${paletteName(row.color)} · ${row.category.kind === 'income' ? 'ingreso' : 'gasto'}`
      : 'Tócala para elegir icono y color'

function onRow(row: Row) {
  if (row.failed) return void onApply([row])
  editing.value = editing.value === row.category.id ? '' : row.category.id
}
/** Quien elige a mano lo quiere aplicar; el genérico no hay que aplicarlo. */
function onPick(row: Row) {
  row.selected = decided(row)
  row.failed = false
}

async function onApply(pending: Row[]) {
  editing.value = ''
  const applied = await apply(pending)
  // Al reintentar una sola pueden quedar otras por aplicar.
  if (applied !== undefined && !chosen.value.length) emit('done', applied)
}
const label = computed(() => {
  const count = chosen.value.length
  return count ? `Aplicar ${count} ${count === 1 ? 'cambio' : 'cambios'}` : 'Aplicar'
})
</script>

<template>
  <SideSheet
    :open="open"
    title="Organizar categorías"
    description="Elige icono y color para las categorías que no tienen uno propio."
    @update:open="(value) => !applying && emit('update:open', value)"
  >
    <p>
      Estas categorías tienen el icono genérico. Te proponemos uno según su nombre: cambia lo que
      quieras. Nada se guarda hasta que aplicas.
    </p>
    <section v-for="group in groups" :key="group.title">
      <h3 class="detail-title">{{ group.title }} ({{ group.rows.length }})</h3>
      <p v-if="group.hint" class="muted small">{{ group.hint }}</p>
      <ul class="review-list is-tight">
        <li v-for="row in group.rows" :key="row.category.id">
          <div class="review-head">
            <label class="review-check">
              <input
                v-model="row.selected"
                type="checkbox"
                :aria-label="`Aplicar a ${row.category.name}`"
                :disabled="applying || !decided(row)"
              />
            </label>
            <button
              type="button"
              class="review-row"
              :aria-expanded="row.failed ? undefined : editing === row.category.id"
              :disabled="applying"
              @click="onRow(row)"
            >
              <CategoryDot :icon="row.icon" :color="row.color" :name="row.category.name" />
              <span class="movement-text">
                <span class="movement-title">{{ row.category.name }}</span>
                <span :class="row.failed ? 'field-error' : 'movement-sub'">{{ caption(row) }}</span>
              </span>
              <RotateCw v-if="row.failed" :size="18" aria-hidden="true" />
              <ChevronDown
                v-else
                class="row-chevron"
                :class="{ 'is-open': editing === row.category.id }"
                :size="18"
                aria-hidden="true"
              />
            </button>
          </div>
          <div v-if="editing === row.category.id" class="form-part review-edit">
            <IconChoices
              v-model="row.icon"
              :name="`icon-${row.category.id}`"
              :kind="row.category.kind"
              :color="row.color"
              @pick="onPick(row)"
            />
            <ColorSwatches
              v-model="row.color"
              :palette="categoryPalette"
              :name="`color-${row.category.id}`"
              @pick="onPick(row)"
            />
          </div>
        </li>
      </ul>
    </section>
    <ApplyFoot
      :label="label"
      :applying="applying"
      :progress="progress"
      :error="error"
      :disabled="!chosen.length"
      @apply="onApply(chosen)"
      @cancel="emit('update:open', false)"
    />
  </SideSheet>
</template>
