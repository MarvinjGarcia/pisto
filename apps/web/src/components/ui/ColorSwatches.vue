<script setup lang="ts">
import { computed } from 'vue'
import { Check, SlidersHorizontal } from '@lucide/vue'
import type { PaletteColor } from '../../lib/categoryPalette'

// Una fila de colores con nombre. El que ya tenía y no está en la paleta sale el primero; con
// `customizable`, el último abre el selector de color del navegador.
const props = defineProps<{
  palette: readonly PaletteColor[]
  name: string
  disabled?: boolean
  customizable?: boolean
}>()
const emit = defineEmits<{ pick: [hex: string] }>()
const model = defineModel<string>({ required: true })

const known = computed(() => props.palette.find((color) => color.hex === model.value))
const colors = computed(() =>
  known.value || props.customizable
    ? props.palette
    : [{ hex: model.value, name: 'Actual' }, ...props.palette],
)
function customize(event: Event) {
  model.value = (event.target as HTMLInputElement).value.toLowerCase()
  emit('pick', model.value)
}
</script>

<template>
  <fieldset class="swatches" :disabled="disabled">
    <legend class="group-label">
      Color · {{ known?.name ?? (customizable ? 'Personalizado' : 'Actual') }}
    </legend>
    <div class="swatch-grid">
      <label
        v-for="option in colors"
        :key="option.hex"
        class="color-swatch"
        :class="{ 'is-selected': model === option.hex }"
        :style="{ '--swatch': option.hex }"
      >
        <input
          v-model="model"
          type="radio"
          class="visually-hidden"
          :name="name"
          :value="option.hex"
          :aria-label="option.name"
          @change="emit('pick', option.hex)"
        />
        <Check v-if="model === option.hex" :size="18" aria-hidden="true" />
      </label>
      <label
        v-if="customizable"
        class="color-swatch is-custom"
        :class="{ 'is-selected': !known }"
        :style="known ? undefined : { '--swatch': model }"
        title="Personalizar"
      >
        <input
          type="color"
          class="visually-hidden"
          :value="model"
          :disabled="disabled"
          aria-label="Personalizar el color"
          @input="customize"
        />
        <SlidersHorizontal :size="17" aria-hidden="true" />
      </label>
    </div>
  </fieldset>
</template>
