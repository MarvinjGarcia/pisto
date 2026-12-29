<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import type { Category, CategoryChanges, CategoryKind } from '../lib/categories'
import { categoryIcon, genericCategoryIcon } from '../lib/categoryIcons'
import { categoryPalette, defaultCategoryColor, isHexColor } from '../lib/categoryPalette'
import { categoryNamed } from '../lib/categoryRules'
import { suggestCategory } from '../lib/categorySuggestions'
import { useConfirm } from '../stores/confirm'
import CategoryDot from './CategoryDot.vue'
import IconChoices from './categories/IconChoices.vue'
import ColorSwatches from './ui/ColorSwatches.vue'
import SideSheet from './ui/SideSheet.vue'

// Crear o editar una categoría. El nombre de una nueva propone su icono y su color hasta que se elige uno
// a mano, y si ya hay una igual se dice: la archivada se puede recuperar con su historial.
export type CategoryDraft = CategoryChanges & { kind: CategoryKind }

const props = defineProps<{
  open: boolean
  /** La categoría que se edita; `null` para crear una. */
  category: Category | null
  /** Tipo con el que empieza una categoría nueva (el de la pestaña que se está viendo). */
  initialKind: CategoryKind
  /** Desde un movimiento el tipo ya está decidido. */
  fixedKind?: boolean
  /** Lo que se buscaba y no existía: con eso empieza la nueva. */
  initialName?: string
  /** Todas las del espacio, también las archivadas: para avisar si ya hay una igual. */
  existing: Category[]
  stacked?: boolean
  busy: boolean
  /** Se pidió crearla y no se sabe si llegó: solo se puede repetir lo mismo. */
  unsure?: boolean
  error?: string
}>()
const emit = defineEmits<{
  'update:open': [value: boolean]
  save: [data: CategoryDraft]
  /** La archivada que ya se llamaba así, en vez de otra igual. */
  restore: [category: Category]
}>()
const confirm = useConfirm()

const kinds = [
  { value: 'expense', label: 'Gasto' },
  { value: 'income', label: 'Ingreso' },
] as const
const name = ref('')
const kind = ref<CategoryKind>('expense')
const color = ref(defaultCategoryColor)
const icon = ref(genericCategoryIcon)
/** Se eligió icono o color a mano: el nombre deja de proponerlos. */
const chosen = ref(false)
const problem = ref('')
const first = ref({ name: '', color: '', icon: '' })

const creating = computed(() => props.category === null)
const locked = computed(() => props.busy || !!props.unsure)
const dirty = computed(
  () =>
    name.value.trim() !== first.value.name.trim() ||
    (creating.value
      ? chosen.value
      : icon.value !== first.value.icon || color.value !== first.value.color),
)
/** La que se está creando puede haber llegado ya: no es «otra igual». */
const twin = computed(() =>
  props.unsure || (!creating.value && !dirty.value)
    ? undefined
    : categoryNamed(name.value, kind.value, props.existing, props.category?.id),
)

watch(
  () => props.open,
  (open) => {
    if (!open) return
    name.value = props.category?.name ?? props.initialName ?? ''
    kind.value = props.category?.kind ?? props.initialKind
    color.value = isHexColor(props.category?.color)
      ? props.category.color.toLowerCase()
      : defaultCategoryColor
    icon.value = categoryIcon(props.category?.icon).id
    chosen.value = false
    problem.value = ''
    first.value = { name: name.value, color: color.value, icon: icon.value }
    suggest()
  },
  { immediate: true },
)
function suggest() {
  if (!creating.value || chosen.value) return
  const guess = suggestCategory(name.value, kind.value)
  icon.value = guess?.icon ?? genericCategoryIcon
  color.value = guess?.color ?? defaultCategoryColor
}
function setKind(value: CategoryKind) {
  kind.value = value
  suggest()
}

function onAutoFocus(event: Event) {
  if (!creating.value) return
  event.preventDefault()
  document.getElementById('category-name')?.focus()
}
async function close() {
  if (props.busy) return
  if (
    (props.unsure || dirty.value) &&
    !(await confirm({
      title: props.unsure ? '¿Salir sin confirmar?' : '¿Salir sin guardar?',
      message: props.unsure
        ? `No sabemos si «${name.value.trim()}» llegó a crearse. Mírala en la lista antes de crearla otra vez.`
        : creating.value
          ? 'La categoría aún no se ha creado.'
          : `Los cambios de «${props.category!.name}» no se han guardado.`,
      confirmLabel: props.unsure ? 'Salir' : 'Descartar',
      cancelLabel: 'Seguir aquí',
      tone: 'danger',
    }))
  )
    return
  emit('update:open', false)
}
function submit() {
  if (props.busy) return
  if (!name.value.trim()) {
    problem.value = 'Escribe un nombre para la categoría.'
    document.getElementById('category-name')?.focus()
    return
  }
  // Sin cambios no hay nada que guardar.
  if (!creating.value && !dirty.value) return emit('update:open', false)
  emit('save', { name: name.value.trim(), kind: kind.value, color: color.value, icon: icon.value })
}
</script>

<template>
  <SideSheet
    :open="open"
    :title="creating ? 'Nueva categoría' : 'Editar categoría'"
    description="Nombre, tipo, icono y color de la categoría."
    :stacked="stacked"
    @update:open="(value) => !value && close()"
    @auto-focus="onAutoFocus"
  >
    <form class="movement-form" novalidate @submit.prevent.stop="submit">
      <div class="category-name">
        <CategoryDot :icon="icon" :color="color" :name="name.trim() || '?'" :size="56" />
        <label class="field">
          <span>Nombre</span>
          <input
            id="category-name"
            v-model="name"
            maxlength="100"
            autocomplete="off"
            placeholder="Ej. Alimentación o Salario"
            :disabled="locked"
            :aria-invalid="problem ? 'true' : undefined"
            :aria-describedby="problem ? 'category-name-error' : undefined"
            @input="((problem = ''), suggest())"
          />
          <small v-if="problem" id="category-name-error" class="field-error">{{ problem }}</small>
        </label>
      </div>
      <div v-if="twin" class="notice twin-notice" role="status">
        <p>
          {{
            twin.archived_at
              ? `Ya tienes «${twin.name.trim()}», archivada.`
              : creating
                ? `Ya tienes «${twin.name.trim()}». Si la creas, habrá dos iguales.`
                : `Ya tienes otra «${twin.name.trim()}».`
          }}
        </p>
        <button
          v-if="twin.archived_at && creating"
          type="button"
          class="link-button"
          :disabled="busy"
          @click="emit('restore', twin)"
        >
          Restaurar
        </button>
      </div>

      <fieldset v-if="creating && !fixedKind" class="chip-choice" :disabled="locked">
        <legend class="visually-hidden">Tipo de categoría</legend>
        <label
          v-for="option in kinds"
          :key="option.value"
          class="chip"
          :class="{ 'is-selected': kind === option.value }"
        >
          <input
            type="radio"
            class="visually-hidden"
            name="category-kind"
            :value="option.value"
            :checked="kind === option.value"
            @change="setKind(option.value)"
          />
          {{ option.label }}
        </label>
      </fieldset>
      <p v-else class="muted small">
        {{ kind === 'income' ? 'De ingresos.' : 'De gastos.' }}
        {{ creating ? '' : 'El tipo no se puede cambiar.' }}
      </p>

      <IconChoices
        v-model="icon"
        name="category-icon"
        :kind="kind"
        :color="color"
        :disabled="locked"
        @pick="chosen = true"
      />
      <ColorSwatches
        v-model="color"
        :palette="categoryPalette"
        name="category-color"
        :disabled="locked"
        @pick="chosen = true"
      />

      <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      <div class="sheet-actions">
        <button type="submit" class="btn btn-primary" :disabled="busy" :aria-busy="busy">
          {{
            busy
              ? 'Guardando…'
              : unsure
                ? 'Reintentar'
                : creating
                  ? 'Crear categoría'
                  : 'Guardar cambios'
          }}
        </button>
        <button type="button" class="btn btn-ghost" :disabled="busy" @click="close">
          Cancelar
        </button>
      </div>
    </form>
  </SideSheet>
</template>
