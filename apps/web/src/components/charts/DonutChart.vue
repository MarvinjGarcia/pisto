<script setup lang="ts">
import { computed } from 'vue'
import { formatAmount } from '../../lib/money'

// Anillo con las categorías del periodo (las cinco mayores y «Otras»). El texto central es el
// total; cada tramo se dibuja con `stroke-dasharray` sobre una circunferencia de longitud 100.
export interface DonutSlice {
  name: string
  amount: bigint
  color: string
}
const props = defineProps<{
  slices: DonutSlice[]
  total: bigint
  currency: string
  label: string
}>()
const arcs = computed(() => {
  let offset = 0
  return props.slices
    .filter((slice) => slice.amount > 0n && props.total > 0n)
    .map((slice) => {
      const share = Number((slice.amount * 100000n) / props.total) / 1000
      const arc = { ...slice, share, offset, length: Math.max(share - 0.8, 0.3) }
      offset += share
      return arc
    })
})
</script>

<template>
  <div class="donut" role="img" :aria-label="label">
    <svg viewBox="0 0 100 100" aria-hidden="true">
      <circle class="donut-track" cx="50" cy="50" r="38" pathLength="100" />
      <circle
        v-for="(arc, index) in arcs"
        :key="arc.name"
        class="donut-arc"
        cx="50"
        cy="50"
        r="38"
        pathLength="100"
        :stroke="arc.color"
        :stroke-dasharray="`${arc.length} ${100 - arc.length}`"
        :stroke-dashoffset="-arc.offset - 0.4"
        :style="{ '--i': index }"
      />
    </svg>
    <p class="donut-center tabular">
      <strong>{{ formatAmount(total, currency) }}</strong>
      <span class="muted">total</span>
    </p>
  </div>
</template>
