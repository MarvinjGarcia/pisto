<script setup lang="ts">
import { computed } from 'vue'
import { formatPercent } from '../../lib/chartMath'
import { formatAmount } from '../../lib/money'
import type { CategoryTotal } from '../../lib/statistics'
import DonutChart, { type DonutSlice } from './DonutChart.vue'

// «En qué gastas»: el anillo y, al lado, la lista con porcentaje e importe. Las cinco categorías
// mayores tienen color propio; el resto se agrupa en «Otras». Tocar una fila la abre en Movimientos.
const props = withDefaults(
  defineProps<{
    rows: CategoryTotal[]
    currency: string
    kind: 'expense' | 'income'
    compact?: boolean
  }>(),
  { compact: false },
)
const emit = defineEmits<{ select: [row: CategoryTotal] }>()

const total = computed(() => props.rows.reduce((sum, row) => sum + row.amount, 0n))
const top = computed(() => props.rows.slice(0, 5))
const others = computed(() => props.rows.slice(5))
const otherTotal = computed(() => others.value.reduce((sum, row) => sum + row.amount, 0n))
const colorOf = (index: number) => `var(--color-chart-${index + 1})`
const slices = computed<DonutSlice[]>(() => [
  ...top.value.map((row, index) => ({ name: row.name, amount: row.amount, color: colorOf(index) })),
  ...(otherTotal.value > 0n
    ? [{ name: 'Otras', amount: otherTotal.value, color: 'var(--color-chart-other)' }]
    : []),
])
const label = computed(
  () =>
    `${props.kind === 'expense' ? 'Gastos' : 'Ingresos'} por categoría, ${formatAmount(total.value, props.currency)} en total: ` +
    slices.value.map((s) => `${s.name} ${formatPercent(s.amount, total.value)}`).join(', '),
)
</script>

<template>
  <div v-if="rows.length" class="breakdown" :class="{ 'is-compact': compact }">
    <DonutChart :slices="slices" :total="total" :currency="currency" :label="label" />
    <ul class="breakdown-list">
      <li v-for="(row, index) in top" :key="row.id ?? row.name">
        <button type="button" class="breakdown-row" @click="emit('select', row)">
          <span class="swatch" :style="{ background: colorOf(index) }" aria-hidden="true" />
          <span class="breakdown-name">{{ row.name }}</span>
          <span class="muted tabular">{{ formatPercent(row.amount, total) }}</span>
          <span v-if="!compact" class="tabular breakdown-amount">{{
            formatAmount(row.amount, currency)
          }}</span>
        </button>
      </li>
      <li v-if="otherTotal > 0n">
        <div class="breakdown-row is-static">
          <span class="swatch" style="background: var(--color-chart-other)" aria-hidden="true" />
          <span class="breakdown-name">Otras ({{ others.length }})</span>
          <span class="muted tabular">{{ formatPercent(otherTotal, total) }}</span>
          <span v-if="!compact" class="tabular breakdown-amount">{{
            formatAmount(otherTotal, currency)
          }}</span>
        </div>
      </li>
    </ul>
  </div>
</template>
