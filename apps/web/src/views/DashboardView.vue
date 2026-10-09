<script setup lang="ts">
import { onMounted, onUnmounted, ref, computed } from 'vue'
import { useWorkspace } from '../modules/finance/workspace'
import { listAccounts, type Account } from '../lib/accounts'
import { formatMoney } from '../lib/money'
const workspace = useWorkspace()
const accounts = ref<Account[]>([])
const loading = ref(true)
const error = ref('')
const abort = new AbortController()
const totals = computed(() => {
  const result: Record<string, bigint> = {}
  for (const account of accounts.value)
    if (account.include_in_total)
      result[account.currency] = (result[account.currency] ?? 0n) + BigInt(account.balance_minor)
  return result
})
async function load() {
  if (!workspace.value) return
  loading.value = true
  error.value = ''
  try {
    accounts.value = await listAccounts(workspace.value.id, abort.signal, 'all')
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value = cause instanceof Error ? cause.message : 'No pudimos cargar el resumen.'
  } finally {
    loading.value = false
  }
}
onMounted(load)
onUnmounted(() => abort.abort())
</script>
<template>
  <section class="panel module-panel">
    <p class="eyebrow">Vista general</p>
    <h1>Resumen</h1>
    <p>{{ workspace?.name }} · Tus saldos, sin mezclar monedas.</p>
    <p v-if="loading" role="status">Cargando saldos…</p>
    <div v-else-if="error" role="alert">
      <p>{{ error }}</p>
      <button @click="load">Reintentar</button>
    </div>
    <template v-else>
      <div class="summary-grid">
        <article v-for="(amount, currency) in totals" :key="currency" class="summary-card">
          <span>Saldo incluido · {{ currency }}</span
          ><strong>{{ formatMoney(amount.toString(), currency) }}</strong>
        </article>
        <article class="summary-card">
          <span>Cuentas financieras</span><strong>{{ accounts.length }}</strong>
        </article>
      </div>
      <p v-if="!accounts.length">Empieza creando una cuenta y las categorías que necesitas.</p>
      <div class="module-shortcuts">
        <RouterLink to="/dashboard/accounts">Administrar cuentas →</RouterLink>
        <RouterLink to="/dashboard/categories">Organizar categorías →</RouterLink>
        <RouterLink to="/dashboard/transactions">Registrar un movimiento →</RouterLink>
      </div>
    </template>
  </section>
</template>
