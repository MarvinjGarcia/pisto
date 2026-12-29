<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import type { CategoryKind } from '../../lib/categories'
import { categoryIcon, genericCategoryIcon } from '../../lib/categoryIcons'
import { iconChoices } from '../../lib/categoryRules'
import IconPicker from '../ui/IconPicker.vue'

// Unos pocos iconos a la vista, los que van con el elegido, y «Más iconos» para el catálogo entero.
// Tocar uno no mueve los demás.
const props = defineProps<{
  name: string
  kind: CategoryKind
  color: string
  disabled?: boolean
}>()
const emit = defineEmits<{ pick: [id: string] }>()
const model = defineModel<string>({ required: true })

const more = ref(false)
const shown = ref(iconChoices(model.value, props.kind))
watch([model, () => props.kind], ([icon, kind], [, before]) => {
  if (!shown.value.includes(icon) || kind !== before) shown.value = iconChoices(icon, kind)
})
const title = computed(() =>
  model.value === genericCategoryIcon ? 'Icono' : `Icono · ${categoryIcon(model.value).label}`,
)
</script>

<template>
  <div class="field" :style="{ '--dot': color }">
    <div class="card-line">
      <span class="group-label">{{ title }}</span>
      <button
        type="button"
        class="link-button"
        :aria-expanded="more"
        :disabled="disabled"
        @click="more = !more"
      >
        {{ more ? 'Menos' : 'Más iconos' }}
      </button>
    </div>
    <Transition name="entry-swap" mode="out-in">
      <IconPicker
        v-if="more"
        v-model="model"
        :name="name"
        label="Icono de la categoría"
        :color="color"
        placeholder="Buscar: comida, auto, salud…"
        :disabled="disabled"
        @pick="(id) => emit('pick', id)"
      />
      <fieldset v-else class="icon-choices" :disabled="disabled">
        <legend class="visually-hidden">Icono de la categoría</legend>
        <label
          v-for="id in shown"
          :key="id"
          class="icon-choice"
          :class="{ 'is-selected': id === model }"
          :title="categoryIcon(id).label"
        >
          <input
            v-model="model"
            type="radio"
            class="visually-hidden"
            :name="name"
            :value="id"
            :aria-label="categoryIcon(id).label"
            @change="emit('pick', id)"
          />
          <span class="category-dot">
            <component :is="categoryIcon(id).component" :size="21" aria-hidden="true" />
          </span>
        </label>
      </fieldset>
    </Transition>
  </div>
</template>
