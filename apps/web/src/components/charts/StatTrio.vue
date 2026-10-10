<script setup lang="ts">
import { computed } from 'vue'
import { formatVariation, variationPercent } from '../../lib/chartMath'
import { formatAmount } from '../../lib/money'
import type { CurrencyTotals } from '../../lib/statistics'

// Ingresos, gastos y neto en tres columnas separadas por hilos, con la variación frente al
// periodo anterior bajo cada cifra (verde si el cambio es favorable, tinta si no).
const props = defineProps<{
  totals: CurrencyTotals
  previous?: CurrencyTotals
  currency: string
  hidden?: boolean
}>()
const money = (value: bigint, signed = false) =>
  props.hidden ? '••••' : formatAmount(value, props.currency, { signed })

function change(current: bigint, before: bigint | undefined, upIsGood: boolean) {
  if (!props.previous || before === undefined) return null
  const percent = variationPercent(current, before)
  if (percent === null || percent === 0) return null
  return {
    text: `${percent > 0 ? '↑' : '↓'} ${formatVariation(percent)}`,
    good: upIsGood ? percent > 0 : percent < 0,
  }
}
const income = computed(() => change(props.totals.income, props.previous?.income, true))
const expense = computed(() => change(props.totals.expense, props.previous?.expense, false))
const net = computed(() => {
  const before = props.previous?.net
  if (before === undefined) return null
  const diff = props.totals.net - before
  if (diff === 0n) return null
  return {
    text: `${diff > 0n ? '↑' : '↓'} ${props.hidden ? '••••' : formatAmount(diff < 0n ? -diff : diff, props.currency)}`,
    good: diff > 0n,
  }
})
</script>

<template>
  <div class="trio">
    <div>
      <p class="muted small">Ingresos</p>
      <p class="trio-value tabular" :class="{ 'is-income': !hidden }">{{ money(totals.income) }}</p>
      <p v-if="income" class="trio-delta tabular" :class="{ 'is-good': income.good }">
        {{ income.text }}
      </p>
    </div>
    <div>
      <p class="muted small">Gastos</p>
      <p class="trio-value tabular">{{ money(totals.expense) }}</p>
      <p v-if="expense" class="trio-delta tabular" :class="{ 'is-good': expense.good }">
        {{ expense.text }}
      </p>
    </div>
    <div>
      <p class="muted small">Neto</p>
      <p class="trio-value tabular">{{ money(totals.net, true) }}</p>
      <p v-if="net" class="trio-delta tabular" :class="{ 'is-good': net.good }">{{ net.text }}</p>
    </div>
  </div>
</template>
