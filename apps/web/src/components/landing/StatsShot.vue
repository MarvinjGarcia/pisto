<script setup lang="ts">
import CategoryBreakdown from '../charts/CategoryBreakdown.vue'
import StatTrio from '../charts/StatTrio.vue'
import type { CategoryTotal, CurrencyTotals } from '../../lib/statistics'

// «Estadísticas» con datos de ejemplo: el mes frente al anterior y en qué categorías se fue el gasto.
const totals: CurrencyTotals = {
  currency: 'HNL',
  income: 2800000n,
  expense: 1810000n,
  net: 990000n,
  count: 41,
}
const previous: CurrencyTotals = {
  currency: 'HNL',
  income: 2800000n,
  expense: 2050000n,
  net: 750000n,
  count: 38,
}
const row = (name: string, amount: bigint, count: number): CategoryTotal => ({
  currency: 'HNL',
  kind: 'expense',
  id: name,
  name,
  amount,
  count,
})
const rows = [
  row('Hogar', 800000n, 3),
  row('Comida', 520000n, 14),
  row('Transporte', 260000n, 12),
  row('Salud', 140000n, 4),
  row('Ocio', 90000n, 8),
]
</script>

<template>
  <figure class="shot" aria-hidden="true" inert>
    <div class="chip-row shot-chips">
      <span class="chip">7 días</span>
      <span class="chip">30 días</span>
      <span class="chip is-selected">Este mes</span>
    </div>
    <StatTrio :totals="totals" :previous="previous" currency="HNL" />
    <h3 class="shot-title">En qué gastaste</h3>
    <CategoryBreakdown :rows="rows" currency="HNL" kind="expense" compact />
  </figure>
</template>
