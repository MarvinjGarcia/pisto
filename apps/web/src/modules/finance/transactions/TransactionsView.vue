<script setup lang="ts">
import TransactionsPanel from '../../../components/TransactionsPanel.vue'
import { useWorkspace } from '../workspace'
const workspace = useWorkspace()
</script>
<template>
  <section class="panel module-panel">
    <p class="eyebrow">Actividad financiera</p>
    <h1>Movimientos</h1>
    <p>Registra, revisa y corrige tu actividad financiera.</p>
    <TransactionsPanel v-if="workspace" :workspace="workspace" :lookup-version="0" />
  </section>
</template>
