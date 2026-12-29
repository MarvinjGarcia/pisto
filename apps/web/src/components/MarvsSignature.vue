<script setup lang="ts">
import { useThemeStore } from '../stores/theme'

// «Desarrollado por» y la firma de quien hizo la app. Sigue su manual (`design/brand/marvs`): el archivo
// original, para fondo claro u oscuro, y con aire alrededor. Al cargar es un sello: solo el nombre,
// pequeño. Con `full`, en los créditos, va completa: Bony, el nombre y «SOFTWARE».
defineProps<{ full?: boolean }>()
const theme = useThemeStore()
</script>

<template>
  <p class="marvs-signature" :class="{ 'is-full': full }">
    <span>Desarrollado por</span>
    <img
      :src="`/marvs/${full ? 'principal' : 'nombre'}-${theme.dark ? 'oscuro' : 'claro'}.svg`"
      :width="full ? 200 : 80"
      :height="full ? 48 : 18"
      alt="marvs software"
    />
  </p>
</template>
