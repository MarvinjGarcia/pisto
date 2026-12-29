<script setup lang="ts">
import type { CategoryTotal } from '../../lib/statistics'
import { formatAmount } from '../../lib/money'
import {
  axisEnds,
  comparisonFor,
  currentPeriod,
  periodLabel,
  rangeDays,
} from '../../lib/statsPeriods'
import CategoryRanking from '../statistics/CategoryRanking.vue'
import FlowFigure from '../statistics/FlowFigure.vue'
import PaceChart from '../statistics/PaceChart.vue'
import { categories } from './sample'
import SampleFrame from './SampleFrame.vue'

// «Estadísticas» con datos de ejemplo: un mes que va por el día 20, contra el anterior entero, y en qué
// se fue. Los nombres y las fechas los ponen las mismas reglas de la pantalla.
const today = new Date()
const now = new Date(today.getFullYear(), today.getMonth(), 20)
const period = currentPeriod('month')
const comparison = comparisonFor(period, now)
/** Lo que se llevaba cada día, a partir de lo gastado ese día en cientos de lempiras. */
const accumulated = (days: number[]) => {
  let sum = 0n
  return days.map((day) => (sum += BigInt(day) * 10000n))
}
const current = accumulated([65, 4, 3, 0, 12, 5, 2, 0, 9, 14, 3, 6, 0, 11, 20, 2, 5, 8, 0, 12])
const previous = accumulated([
  70, 6, 0, 8, 15, 3, 0, 10, 12, 4, 0, 18, 5, 9, 0, 22, 6, 3, 0, 14, 4, 12, 0, 9, 5, 0, 16, 3, 0, 8,
  6,
]).slice(0, rangeDays(comparison.whole))

const rows = (amounts: [string, bigint][]): CategoryTotal[] =>
  amounts.map(([id, amount]) => ({
    currency: 'HNL',
    kind: 'expense',
    id,
    name: categories.get(id)!.name,
    amount,
    count: 1,
  }))
const spent = rows([
  ['home', 650000n],
  ['market', 520000n],
  ['fuel', 260000n],
  ['health', 190000n],
  ['coffee', 190000n],
])
const before = rows([
  ['home', 650000n],
  ['market', 690000n],
  ['fuel', 210000n],
  ['health', 260000n],
  ['coffee', 240000n],
])
const money = (value: bigint) => formatAmount(value, 'HNL')
</script>

<template>
  <SampleFrame v-slot="{ seen }">
    <section class="card">
      <h2>{{ periodLabel(period, now) }}</h2>
      <div class="figures">
        <FlowFigure
          label="Entró"
          tone="income"
          :value="seen ? 2800000n : 0n"
          currency="HNL"
          :hidden="false"
        />
        <FlowFigure
          label="Salió"
          :value="seen ? 1810000n : 0n"
          currency="HNL"
          :hidden="false"
          selected
        />
        <FlowFigure label="Quedó" :value="seen ? 990000n : 0n" currency="HNL" :hidden="false" />
      </div>
      <p class="stats-change muted">
        <strong class="is-good">{{ money(240000n) }} menos</strong> que {{ comparison.phrase }}
      </p>
      <PaceChart
        :current="current"
        :previous="previous"
        :length="comparison.length"
        :ends="axisEnds(period, comparison.length, now)"
        name="este mes"
        :previous-name="comparison.name"
        label="Gasto de ejemplo"
        :day-at="() => ''"
        :money="money"
      />
    </section>
    <section class="card">
      <CategoryRanking
        :all="false"
        :rows="spent"
        kind="expense"
        :previous="before"
        :phrase="comparison.phrase"
        :categories="categories"
        :money="money"
        :limit="3"
      />
    </section>
  </SampleFrame>
</template>
