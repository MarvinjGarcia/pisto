<script setup lang="ts">
// La silueta de un comercio, del tamaño de su cuadro (el aire de los lados ya va en el trazo) y del color
// del texto. Cada una es un archivo aparte: solo se descargan las que salen en pantalla.
defineProps<{ id: string; size: number }>()
</script>

<template>
  <svg viewBox="0 0 100 100" :width="size" :height="size" fill="currentColor" aria-hidden="true">
    <use :href="`/merchants/${id}.svg#logo`" />
  </svg>
</template>
