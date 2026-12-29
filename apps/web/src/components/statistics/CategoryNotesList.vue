<script setup lang="ts">
import { computed } from 'vue'
import { chartRatio, formatPercent } from '../../lib/chartMath'
import type { CategoryNotes } from '../../lib/statistics'

// En qué se fue una categoría, nota por nota («Netflix», «Spotify»…). Con `most`, solo las mayores: las
// demás se juntan en «Otros».
const props = defineProps<{
  notes: CategoryNotes
  color?: string | null
  money: (value: bigint) => string
  most?: number
}>()
const detailed = computed(() => props.notes.items.length > 0 || props.notes.rest.count > 0)
const rows = computed(() => {
  const { items, rest, unnamed } = props.notes
  const shown = items.slice(0, props.most ?? items.length)
  const others = [...items.slice(shown.length), rest]
  // Con nombre primero; lo que junta varias, al final y más discreto.
  return [
    ...shown.map((item) => ({ ...item, quiet: false })),
    {
      note: 'Otros',
      amount: others.reduce((sum, row) => sum + row.amount, 0n),
      count: others.reduce((sum, row) => sum + row.count, 0),
      quiet: true,
    },
    { note: 'Sin detalle', ...unnamed, quiet: true },
  ].filter((row) => row.count > 0)
})
const largest = computed(() =>
  rows.value.reduce((max, row) => (row.amount > max ? row.amount : max), 0n),
)
</script>

<template>
  <ul v-if="detailed" class="notes-list" :style="{ '--dot': color || undefined }">
    <li v-for="row in rows" :key="row.note" :class="{ 'is-quiet': row.quiet }">
      <span class="ranked-line">
        <span class="ranked-name">{{ row.note }}</span>
        <span class="ranked-amount tabular">{{ money(row.amount) }}</span>
      </span>
      <span class="notes-share">
        <span class="share-bar" aria-hidden="true">
          <i :style="{ '--share': chartRatio(row.amount, largest) }" />
        </span>
        <span class="muted small tabular">
          {{ formatPercent(row.amount, notes.total.amount) }} ·
          {{ row.count === 1 ? '1 vez' : `${row.count} veces` }}
        </span>
      </span>
    </li>
  </ul>
  <p v-else class="muted">
    Aún no hay detalles en las notas de esta categoría. Anota uno corto al registrar, como
    «Netflix», y aquí verás cuánto va a cada uno.
  </p>
</template>
