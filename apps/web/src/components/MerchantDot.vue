<script setup lang="ts">
import { logoColors, type MerchantLogo as Logo } from '../lib/merchants'
import MerchantLogo from './MerchantLogo.vue'

// El logo de un comercio en un cuadro como el de las categorías.
defineProps<{ id: string; logo: Logo; size: number }>()
</script>

<template>
  <span
    class="category-dot merchant"
    :style="{ ...logoColors(logo), width: `${size}px`, height: `${size}px` }"
    aria-hidden="true"
  >
    <MerchantLogo :id="id" :size="size" />
  </span>
</template>
