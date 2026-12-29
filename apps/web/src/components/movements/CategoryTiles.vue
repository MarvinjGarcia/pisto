<script setup lang="ts">
import { computed, nextTick, ref, watch } from 'vue'
import { ArrowLeft, LayoutGrid, Plus, Search } from '@lucide/vue'
import type { Category } from '../../lib/categories'
import { filterCategories } from '../../lib/movementForm'
import CategoryDot from '../CategoryDot.vue'

// Las categorías más usadas como iconos, de cinco en cinco, y al final «Todas», que las abre ahí mismo
// con un buscador. El orden no cambia al elegir: si la elegida no está entre las que se ven, ocupa el
// último sitio y las demás se quedan donde estaban.
const props = defineProps<{
  /** Ya ordenadas: las más usadas primero. */
  categories: Category[]
  /** La elegida la propuso Pisto (por la nota), no la persona. */
  suggested?: boolean
  disabled?: boolean
  /** Sin «Nueva»: solo elegir. */
  withoutNew?: boolean
}>()
const model = defineModel<string>({ required: true })
const emit = defineEmits<{ create: [name: string] }>()

const slots = 9
const all = ref(false)
const query = ref('')
const input = ref<HTMLInputElement | null>(null)
const more = computed(() => props.categories.length > slots)
const shown = computed(() => {
  if (all.value) return filterCategories(props.categories, query.value)
  const list = props.categories.slice(0, slots)
  const picked = props.categories.find((c) => c.id === model.value)
  if (picked && !list.includes(picked)) list[list.length - 1] = picked
  return list
})
watch([more, model], () => {
  all.value = false // También al volver de crear una: ya está elegida.
})

async function openAll() {
  all.value = true
  query.value = ''
  await nextTick()
  // En un teléfono el teclado taparía justo lo que se va a mirar.
  if (!window.matchMedia?.('(pointer: coarse)').matches) input.value?.focus()
}
function pick(id: string) {
  model.value = id
  all.value = false // Tocar la que ya estaba elegida también vuelve.
}
function onEnter() {
  const first = shown.value[0]
  if (query.value.trim() && first) pick(first.id)
}
</script>

<template>
  <div class="tiles" :class="{ 'is-all': all }">
    <div v-if="all" class="tiles-head">
      <button
        type="button"
        class="icon-button"
        aria-label="Volver a las más usadas"
        @click="all = false"
      >
        <ArrowLeft :size="20" aria-hidden="true" />
      </button>
      <div class="search-field">
        <Search :size="18" aria-hidden="true" />
        <label class="visually-hidden" for="category-search">Buscar categoría</label>
        <input
          id="category-search"
          ref="input"
          v-model="query"
          type="search"
          placeholder="Buscar categoría"
          autocomplete="off"
          @keydown.enter.prevent="onEnter"
        />
      </div>
    </div>
    <p v-if="all && !shown.length" class="muted small" role="status">
      No hay ninguna llamada «{{ query.trim() }}».
    </p>
    <TransitionGroup name="tile" tag="div" class="tile-grid" role="group" aria-label="Categoría">
      <button
        v-for="category in shown"
        :key="category.id"
        type="button"
        class="tile"
        :class="{ 'is-selected': model === category.id }"
        :aria-pressed="model === category.id"
        :disabled="disabled"
        :title="category.name"
        @click="pick(category.id)"
      >
        <CategoryDot
          :icon="category.icon"
          :color="category.color"
          :name="category.name"
          :size="48"
        />
        <span class="tile-name">{{ category.name }}</span>
        <span v-if="suggested && model === category.id" class="tile-hint">sugerida</span>
      </button>
      <button
        v-if="more && !all"
        key="all"
        type="button"
        class="tile"
        :disabled="disabled"
        :aria-label="`Ver todas las categorías (${categories.length})`"
        @click="openAll"
      >
        <span class="tile-outline"><LayoutGrid :size="22" aria-hidden="true" /></span>
        <span class="tile-name">Todas</span>
      </button>
      <button
        v-else-if="!withoutNew"
        key="new"
        type="button"
        class="tile"
        :disabled="disabled"
        aria-label="Nueva categoría"
        @click="emit('create', all ? query.trim() : '')"
      >
        <span class="tile-outline"><Plus :size="22" aria-hidden="true" /></span>
        <span class="tile-name">Nueva</span>
      </button>
    </TransitionGroup>
  </div>
</template>
