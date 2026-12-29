<script setup lang="ts">
import CategoryDot from '../CategoryDot.vue'
import { expenses } from './sample'

// Una tira con categorías de ejemplo, como se eligen en Registrar: cada una con su color e icono.
// Decorativa (el texto de la sección dice lo mismo).
</script>

<template>
  <ul class="strip-list" aria-hidden="true">
    <li v-for="category in expenses" :key="category.id" class="tile">
      <CategoryDot :icon="category.icon" :color="category.color" :size="56" />
      <span class="tile-name">{{ category.name }}</span>
    </li>
  </ul>
</template>
