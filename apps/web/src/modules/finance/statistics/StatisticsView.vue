<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { useWorkspace } from '../workspace'
import { listAccounts, type Account } from '../../../lib/accounts'
import { getStatistics, type Statistics } from '../../../lib/statistics'
import { formatMoney } from '../../../lib/money'
const workspace = useWorkspace()
const today = new Date()
const localDate = (date: Date) =>
  `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`
const from = ref(localDate(new Date(today.getFullYear(), today.getMonth() - 5, 1)))
const to = ref(localDate(today))
const accountId = ref('')
const currency = ref('')
const accounts = ref<Account[]>([])
const report = ref<Statistics | null>(null)
const busy = ref(false)
const error = ref('')
let request: AbortController | undefined
const currencies = computed(() => [...new Set(accounts.value.map((a) => a.currency))].sort())
const groups = computed(() =>
  (report.value?.totals ?? []).map((total) => {
    const rows = report.value!.monthly.filter((row) => row.currency === total.currency)
    const maximum = rows.reduce(
      (max, row) =>
        [BigInt(row.income), BigInt(row.expense), max].reduce((a, b) => (a > b ? a : b)),
      1n,
    )
    return { ...total, rows, maximum }
  }),
)
function percent(amount: string, maximum: bigint) {
  return Number((BigInt(amount) * 10000n) / maximum) / 100
}
function breakdown(code: string, kind: string) {
  return (report.value?.categories ?? [])
    .filter((c) => c.currency === code && c.kind === kind)
    .sort((a, b) =>
      BigInt(a.amount) === BigInt(b.amount)
        ? a.name.localeCompare(b.name)
        : BigInt(a.amount) > BigInt(b.amount)
          ? -1
          : 1,
    )
}
async function load() {
  if (!workspace.value || busy.value) return
  if (!from.value || !to.value || from.value > to.value) {
    error.value = 'Revisa el intervalo de fechas.'
    return
  }
  request = new AbortController()
  busy.value = true
  error.value = ''
  report.value = null
  try {
    const [result, lookup] = await Promise.all([
      getStatistics(
        workspace.value.id,
        { from: from.value, to: to.value, accountId: accountId.value, currency: currency.value },
        request.signal,
      ),
      listAccounts(workspace.value.id, request.signal, 'all'),
    ])
    report.value = result
    accounts.value = lookup
  } catch (cause) {
    if (!request.signal.aborted)
      error.value = cause instanceof Error ? cause.message : 'No pudimos cargar las estadísticas.'
  } finally {
    busy.value = false
  }
}
onMounted(load)
onUnmounted(() => request?.abort())
</script>
<template>
  <section class="panel module-panel">
    <p class="eyebrow">Análisis financiero</p>
    <h1>Estadísticas</h1>
    <p>Ingresos y gastos reales, sin transferencias, saldos iniciales ni movimientos anulados.</p>
    <form class="statistics-filters" @submit.prevent="load">
      <label>Desde<input v-model="from" type="date" required :disabled="busy" /></label>
      <label>Hasta<input v-model="to" type="date" required :min="from" :disabled="busy" /></label>
      <label
        >Cuenta<select v-model="accountId" :disabled="busy">
          <option value="">Todas</option>
          <option v-for="account in accounts" :key="account.id" :value="account.id">
            {{ account.name }} · {{ account.currency
            }}{{ account.archived_at ? ' (archivada)' : '' }}
          </option>
        </select></label
      >
      <label
        >Moneda<select v-model="currency" :disabled="busy">
          <option value="">Todas, por separado</option>
          <option v-for="code in currencies" :key="code">{{ code }}</option>
        </select></label
      >
      <button :disabled="busy">{{ busy ? 'Cargando…' : 'Consultar' }}</button>
    </form>
    <p v-if="error" role="alert">{{ error }}</p>
    <p v-if="busy" role="status">Calculando estadísticas…</p>
    <template v-if="report">
      <p>
        Período: {{ report.from }} — {{ report.to }} (ambos incluidos). Zona horaria:
        {{ report.timezone }}.
      </p>
      <p v-if="!groups.length">No hay ingresos o gastos en este período.</p>
      <section v-for="group in groups" :key="group.currency" class="statistics-currency">
        <h2>{{ group.currency }}</h2>
        <div class="summary-grid">
          <article class="summary-card">
            <span>Ingresos</span><strong>{{ formatMoney(group.income, group.currency) }}</strong>
          </article>
          <article class="summary-card">
            <span>Gastos</span><strong>{{ formatMoney(group.expense, group.currency) }}</strong>
          </article>
          <article class="summary-card">
            <span>Neto del período</span
            ><strong>{{ formatMoney(group.net, group.currency) }}</strong>
          </article>
          <article class="summary-card">
            <span>Movimientos</span><strong>{{ group.count }}</strong>
          </article>
        </div>
        <h3>Evolución mensual</h3>
        <p class="chart-legend">
          <span class="legend-income">Ingresos</span> · <span class="legend-expense">Gastos</span>
        </p>
        <div v-for="row in group.rows" :key="row.month" class="chart-month">
          <strong>{{ row.month }}</strong>
          <div class="chart-line">
            <span>Ingreso</span>
            <div class="chart-track">
              <div
                class="chart-bar income"
                :style="{ width: percent(row.income, group.maximum) + '%' }"
              ></div>
            </div>
            <span>{{ formatMoney(row.income, row.currency) }}</span>
          </div>
          <div class="chart-line">
            <span>Gasto</span>
            <div class="chart-track">
              <div
                class="chart-bar expense"
                :style="{ width: percent(row.expense, group.maximum) + '%' }"
              ></div>
            </div>
            <span>{{ formatMoney(row.expense, row.currency) }}</span>
          </div>
          <small>Neto: {{ formatMoney(row.net, row.currency) }}</small>
        </div>
        <section v-for="kind in ['expense', 'income']" :key="kind">
          <h3>{{ kind === 'expense' ? 'Gastos' : 'Ingresos' }} por categoría</h3>
          <p v-if="!breakdown(group.currency, kind).length">Sin movimientos.</p>
          <article
            v-for="category in breakdown(group.currency, kind)"
            :key="category.id ?? 'uncategorized'"
            class="category-stat"
          >
            <div>
              {{ category.name }} · {{ category.count }} movimientos
              <strong>{{ formatMoney(category.amount, group.currency) }}</strong>
            </div>
            <div class="chart-track">
              <div
                class="chart-bar"
                :class="kind === 'income' ? 'income' : 'expense'"
                :style="{
                  width:
                    percent(
                      category.amount,
                      BigInt(kind === 'income' ? group.income : group.expense) || 1n,
                    ) + '%',
                }"
              ></div>
            </div>
            <small
              >{{
                percent(
                  category.amount,
                  BigInt(kind === 'income' ? group.income : group.expense) || 1n,
                ).toFixed(1)
              }}
              %</small
            >
          </article>
        </section>
      </section>
    </template>
  </section>
</template>
