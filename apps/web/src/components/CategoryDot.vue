<script setup lang="ts">
import { computed } from 'vue'
import { categoryIcon, genericCategoryIcon } from '../lib/categoryIcons'
import { merchantOfCategory } from '../lib/merchants'
import MerchantDot from './MerchantDot.vue'

// El círculo de color con el icono de la categoría, como en la app móvil: fondo suave del
// color y el icono en el color pleno. Si solo tiene el icono genérico, con su inicial: así se reconoce
// sin haber elegido uno. Y si se llama como un comercio conocido («Amazon»), con su logo.
const props = withDefaults(
  defineProps<{
    icon?: string | null
    color?: string | null
    /** Con él, la que no tiene icono propio lleva su inicial o su logo. */
    name?: string | null
    size?: number
  }>(),
  { icon: null, color: null, name: null, size: 40 },
)
const safeColor = computed(() =>
  props.color && /^#[0-9a-f]{6}$/i.test(props.color) ? props.color : '#8A8272',
)
const icon = computed(() => categoryIcon(props.icon))
const merchant = computed(() => merchantOfCategory(props))
const initial = computed(() =>
  icon.value.id === genericCategoryIcon ? [...(props.name?.trim() ?? '')][0]?.toUpperCase() : '',
)
</script>

<template>
  <MerchantDot v-if="merchant?.logo" :id="merchant.id" :logo="merchant.logo" :size="size" />
  <span
    v-else
    class="category-dot"
    :style="{ '--dot': safeColor, width: `${size}px`, height: `${size}px` }"
    aria-hidden="true"
  >
    <b v-if="initial" :style="{ fontSize: `${Math.round(size * 0.44)}px` }">{{ initial }}</b>
    <component :is="icon.component" v-else :size="Math.round(size * 0.5)" />
  </span>
</template>
