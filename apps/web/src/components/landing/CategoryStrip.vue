<script setup lang="ts">
import CategoryDot from '../CategoryDot.vue'

// Una tira con categorías de ejemplo, cada una con su color e icono: lo único colorido de la
// página, igual que en la app. Decorativa (el texto de la sección dice lo mismo).
const items = [
  ['Mercado', 'shopping-cart', '#d9622b'],
  ['Café', 'coffee', '#8a5a32'],
  ['Gasolina', 'fuel', '#8a5a9b'],
  ['Alquiler', 'house', '#2f6fb3'],
  ['Salario', 'briefcase-business', '#1d7a50'],
  ['Salud', 'heart', '#c2456b'],
  ['Internet', 'wifi', '#2b7c86'],
  ['Regalos', 'gift', '#a9507f'],
  ['Escuela', 'graduation-cap', '#6366f1'],
  ['Mascotas', 'paw-print', '#6c8e23'],
  ['Cine', 'film', '#5b6e86'],
  ['Pizza', 'pizza', '#8a6a1f'],
] as const
</script>

<template>
  <ul class="strip-list" aria-hidden="true">
    <li v-for="[name, icon, color] in items" :key="name" class="chip">
      <CategoryDot :icon="icon" :color="color" :size="26" />
      {{ name }}
    </li>
  </ul>
</template>
