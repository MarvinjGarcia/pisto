<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { Check, Search } from '@lucide/vue'
import type { Category, CategoryChanges, CategoryKind } from '../lib/categories'
import {
  categoryIcon,
  categoryIconCatalog,
  categoryIconGroups,
  genericCategoryIcon,
} from '../lib/categoryIcons'
import {
  categoryPalette,
  defaultCategoryColor,
  isHexColor,
  paletteName,
} from '../lib/categoryPalette'
import { foldText } from '../lib/search'
import CategoryDot from './CategoryDot.vue'
import SegmentedControl from './ui/SegmentedControl.vue'
import SideSheet from './ui/SideSheet.vue'

export type CategoryDraft = CategoryChanges & { kind: CategoryKind }

const props = defineProps<{
  open: boolean
  /** La categoría que se edita; `null` para crear una. */
  category: Category | null
  /** Tipo con el que empieza una categoría nueva (el de la pestaña que se está viendo). */
  initialKind: CategoryKind
  busy: boolean
  error?: string
}>()
const emit = defineEmits<{ 'update:open': [value: boolean]; save: [data: CategoryDraft] }>()

const kinds = [
  { value: 'expense', label: 'Gasto' },
  { value: 'income', label: 'Ingreso' },
] as const
const name = ref('')
const kind = ref<CategoryKind>('expense')
const color = ref(defaultCategoryColor)
const icon = ref(genericCategoryIcon)
const search = ref('')
const problem = ref('')
const editing = computed(() => props.category !== null)

watch(
  () => props.open,
  (open) => {
    if (!open) return
    name.value = props.category?.name ?? ''
    kind.value = props.category?.kind ?? props.initialKind
    color.value = isHexColor(props.category?.color)
      ? props.category.color.toLowerCase()
      : defaultCategoryColor
    icon.value = categoryIcon(props.category?.icon).id
    search.value = ''
    problem.value = ''
  },
  { immediate: true },
)

// Un color que no es de la paleta (de una categoría antigua) se conserva como una opción más.
const colors = computed(() =>
  categoryPalette.some((c) => c.hex === color.value)
    ? categoryPalette
    : [{ hex: color.value, name: 'Actual' }, ...categoryPalette],
)
const matches = computed(() => {
  const query = foldText(search.value.trim())
  return categoryIconCatalog.filter(
    (item) => !query || foldText(`${item.label} ${item.group} ${item.keywords}`).includes(query),
  )
})
const sections = computed(() =>
  search.value.trim()
    ? [{ title: '', icons: matches.value }]
    : categoryIconGroups.map((group) => ({
        title: group,
        icons: categoryIconCatalog.filter((item) => item.group === group),
      })),
)

function submit() {
  if (props.busy) return
  if (!name.value.trim()) {
    problem.value = 'Escribe un nombre para la categoría.'
    document.getElementById('category-name')?.focus()
    return
  }
  problem.value = ''
  emit('save', { name: name.value.trim(), kind: kind.value, color: color.value, icon: icon.value })
}
</script>

<template>
  <SideSheet
    :open="open"
    :title="editing ? 'Editar categoría' : 'Nueva categoría'"
    description="Nombre, tipo, color e icono de la categoría."
    @update:open="(value) => emit('update:open', value)"
  >
    <form class="movement-form" novalidate @submit.prevent="submit">
      <div class="category-preview">
        <CategoryDot :icon="icon" :color="color" :size="48" />
        <strong>{{ name.trim() || 'Vista previa' }}</strong>
      </div>

      <label class="field">
        <span>Nombre</span>
        <input
          id="category-name"
          v-model="name"
          maxlength="100"
          autocomplete="off"
          placeholder="Ej. Alimentación o Salario"
          :disabled="busy"
          :aria-invalid="problem ? 'true' : undefined"
          :aria-describedby="problem ? 'category-name-error' : undefined"
        />
        <small v-if="problem" id="category-name-error" class="field-error">{{ problem }}</small>
      </label>

      <div v-if="!editing" class="field">
        <span class="group-label">Tipo</span>
        <SegmentedControl
          v-model="kind"
          :options="kinds"
          label="Tipo de categoría"
          name="category-kind"
          :disabled="busy"
        />
      </div>
      <p v-else class="muted small">
        Tipo: {{ category?.kind === 'income' ? 'ingreso' : 'gasto' }}. No se cambia para proteger el
        historial.
      </p>

      <fieldset class="swatches" :disabled="busy">
        <legend class="group-label">Color · {{ paletteName(color) }}</legend>
        <div class="swatch-grid">
          <label
            v-for="option in colors"
            :key="option.hex"
            class="color-swatch"
            :class="{ 'is-selected': color === option.hex }"
            :style="{ '--swatch': option.hex }"
          >
            <input
              v-model="color"
              type="radio"
              class="visually-hidden"
              name="category-color"
              :value="option.hex"
              :aria-label="option.name"
            />
            <Check v-if="color === option.hex" :size="18" aria-hidden="true" />
          </label>
        </div>
      </fieldset>

      <div class="field">
        <span class="group-label">Icono · {{ categoryIcon(icon).label }}</span>
        <div class="search-field">
          <Search :size="18" aria-hidden="true" />
          <label class="visually-hidden" for="icon-search">Buscar un icono</label>
          <input
            id="icon-search"
            v-model="search"
            type="search"
            placeholder="Buscar: comida, auto, salud…"
            autocomplete="off"
            :disabled="busy"
            @keydown.enter.prevent
          />
        </div>
        <fieldset class="icon-picker" :disabled="busy">
          <legend class="visually-hidden">Icono de la categoría</legend>
          <p v-if="!matches.length" class="muted small" role="status">
            No hay iconos para «{{ search.trim() }}».
          </p>
          <template v-for="section in sections" :key="section.title">
            <h3 v-if="section.title && section.icons.length" class="icon-group">
              {{ section.title }}
            </h3>
            <div class="icon-grid">
              <label
                v-for="item in section.icons"
                :key="item.id"
                class="icon-option"
                :class="{ 'is-selected': icon === item.id }"
                :style="{ '--dot': color }"
                :title="item.label"
              >
                <input
                  v-model="icon"
                  type="radio"
                  class="visually-hidden"
                  name="category-icon"
                  :value="item.id"
                  :aria-label="item.label"
                />
                <component :is="item.component" :size="22" aria-hidden="true" />
              </label>
            </div>
          </template>
        </fieldset>
      </div>

      <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      <div class="sheet-actions">
        <button type="submit" class="btn btn-primary" :disabled="busy" :aria-busy="busy">
          {{ busy ? 'Guardando…' : editing ? 'Guardar cambios' : 'Crear categoría' }}
        </button>
        <button
          type="button"
          class="btn btn-ghost"
          :disabled="busy"
          @click="emit('update:open', false)"
        >
          Cancelar
        </button>
      </div>
    </form>
  </SideSheet>
</template>
