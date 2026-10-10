<script setup lang="ts">
import { computed } from 'vue'
import { categoryIcon } from '../lib/categoryIcons'

// El círculo de color con el icono de la categoría, como en la app móvil: fondo suave del
// color y el icono en el color pleno.
const props = withDefaults(
  defineProps<{ icon?: string | null; color?: string | null; size?: number }>(),
  { icon: null, color: null, size: 40 },
)
const safeColor = computed(() =>
  props.color && /^#[0-9a-f]{6}$/i.test(props.color) ? props.color : '#8A8272',
)
const component = computed(() => categoryIcon(props.icon).component)
</script>

<template>
  <span
    class="category-dot"
    :style="{ '--dot': safeColor, width: `${size}px`, height: `${size}px` }"
    aria-hidden="true"
  >
    <component :is="component" :size="Math.round(size * 0.5)" />
  </span>
</template>
