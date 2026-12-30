<script setup lang="ts">
import { computed } from 'vue'
import type { Category } from '../lib/categories'
import { merchantOf } from '../lib/merchants'
import CategoryDot from './CategoryDot.vue'
import MerchantDot from './MerchantDot.vue'

// Lo que identifica un ingreso o gasto: el logo del comercio que nombra su nota o, si no se reconoce
// ninguno, la ficha de su categoría.
const props = withDefaults(
  defineProps<{ note?: string | null; category?: Category; size?: number }>(),
  { note: null, category: undefined, size: 40 },
)
const merchant = computed(() => merchantOf(props.note))
</script>

<template>
  <MerchantDot v-if="merchant?.logo" :id="merchant.id" :logo="merchant.logo" :size="size" />
  <CategoryDot
    v-else
    :icon="merchant?.icon ?? category?.icon"
    :color="category?.color"
    :name="category?.name"
    :size="size"
  />
</template>
