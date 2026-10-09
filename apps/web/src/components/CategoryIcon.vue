<script setup lang="ts">
import { computed } from 'vue'
import {
  Tag,
  ShoppingCart,
  Utensils,
  Car,
  House,
  Heart,
  BriefcaseBusiness,
  Banknote,
  Gift,
  Wallet,
} from '@lucide/vue'
import type { CategoryIconName } from '../lib/categories'

const props = defineProps<{ icon: string | null; color?: string | null }>()
const icons = {
  tag: Tag,
  'shopping-cart': ShoppingCart,
  utensils: Utensils,
  car: Car,
  house: House,
  heart: Heart,
  'briefcase-business': BriefcaseBusiness,
  banknote: Banknote,
  gift: Gift,
  wallet: Wallet,
}
const component = computed(() =>
  props.icon && Object.keys(icons).includes(props.icon)
    ? icons[props.icon as CategoryIconName]
    : Tag,
)
const safeColor = computed(() =>
  props.color && /^#[0-9a-f]{6}$/i.test(props.color) ? props.color : '#18864b',
)
</script>
<template>
  <component :is="component" :size="24" :style="{ color: safeColor }" aria-hidden="true" />
</template>
