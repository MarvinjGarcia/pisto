<script setup lang="ts">
import CategoriesPanel from '../../../components/CategoriesPanel.vue'
import { useWorkspace } from '../workspace'
const workspace = useWorkspace()
</script>
<template>
  <section class="panel module-panel">
    <p class="eyebrow">Organización</p>
    <h1>Categorías</h1>
    <p>Clasifica tus ingresos y gastos con colores e iconos.</p>
    <CategoriesPanel v-if="workspace" :workspace="workspace" />
  </section>
</template>
