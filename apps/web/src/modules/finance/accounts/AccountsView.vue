<script setup lang="ts">
import AccountsPanel from '../../../components/AccountsPanel.vue'
import { useWorkspace } from '../workspace'
const workspace = useWorkspace()
</script>
<template>
  <section class="panel module-panel">
    <p class="eyebrow">Organización</p>
    <h1>Cuentas</h1>
    <p>Administra tus cuentas y consulta sus saldos.</p>
    <AccountsPanel v-if="workspace" :workspace="workspace" :refresh-key="0" />
  </section>
</template>
