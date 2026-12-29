<script setup lang="ts">
import { computed } from 'vue'
import { categoryIcon, genericCategoryIcon } from '../lib/categoryIcons'

// El círculo de color con el icono de la categoría, como en la app móvil: fondo suave del
// color y el icono en el color pleno. Si solo tiene el icono genérico, con su inicial: así se reconoce
// sin haber elegido uno.
const props = withDefaults(
  defineProps<{
    icon?: string | null
    color?: string | null
    /** Con él, la que no tiene icono propio lleva su inicial. */
    name?: string | null
    size?: number
  }>(),
  { icon: null, color: null, name: null, size: 40 },
)
const safeColor = computed(() =>
  props.color && /^#[0-9a-f]{6}$/i.test(props.color) ? props.color : '#8A8272',
)
const icon = computed(() => categoryIcon(props.icon))
const initial = computed(() =>
  icon.value.id === genericCategoryIcon ? [...(props.name?.trim() ?? '')][0]?.toUpperCase() : '',
)
</script>

<template>
  <span
    class="category-dot"
    :style="{ '--dot': safeColor, width: `${size}px`, height: `${size}px` }"
    aria-hidden="true"
  >
    <b v-if="initial" :style="{ fontSize: `${Math.round(size * 0.44)}px` }">{{ initial }}</b>
    <component :is="icon.component" v-else :size="Math.round(size * 0.5)" />
  </span>
</template>
