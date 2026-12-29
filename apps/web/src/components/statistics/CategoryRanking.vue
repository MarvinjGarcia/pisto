<script setup lang="ts">
import { computed } from 'vue'
import { chartRatio, formatShare, wholePercents } from '../../lib/chartMath'
import type { Category } from '../../lib/categories'
import type { CategoryTotal } from '../../lib/statistics'
import CategoryDot from '../CategoryDot.vue'
import RankedRow from './RankedRow.vue'

// En qué se fue (o de dónde vino), de mayor a menor. Las que no caben en `limit` se resumen en un
// renglón; «Ver todo» las enseña.
const props = defineProps<{
  rows: CategoryTotal[]
  kind: 'expense' | 'income'
  /** Las mismas en el período con que se compara; null si no se sabe o no hubo nada. */
  previous: CategoryTotal[] | null
  /** «al 28 de noviembre». */
  phrase: string
  categories: Map<string, Category>
  money: (value: bigint) => string
  limit: number
}>()
const all = defineModel<boolean>('all', { required: true })
const emit = defineEmits<{ open: [row: CategoryTotal] }>()

const sum = (rows: CategoryTotal[]) => rows.reduce((total, row) => total + row.amount, 0n)
const shares = computed(() => wholePercents(props.rows.map((row) => row.amount)))
const total = computed(() => sum(props.rows))
const shown = computed(() => (all.value ? props.rows : props.rows.slice(0, props.limit)))
const rest = computed(() => props.rows.slice(shown.value.length))

/** «L 860.00 menos», «igual» o «nuevo» frente al período anterior. */
function change(row: CategoryTotal) {
  if (!props.previous) return {}
  const before = sum(props.previous.filter((other) => other.id === row.id))
  if (!before) return { change: 'nuevo', hint: `nada ${props.phrase}` }
  const diff = row.amount - before
  if (!diff) return { change: 'igual', hint: `igual que ${props.phrase}` }
  const text = `${props.money(diff < 0n ? -diff : diff)} ${diff > 0n ? 'más' : 'menos'}`
  return {
    change: text,
    hint: `${text} que ${props.phrase}`,
    strong: diff > 0n === (props.kind === 'expense'),
  }
}
const look = (row: CategoryTotal) => props.categories.get(row.id ?? '')
</script>

<template>
  <ul class="ranking">
    <RankedRow
      v-for="(row, i) in shown"
      :key="`${kind}-${row.id ?? row.name}`"
      :index="i"
      :name="row.name"
      :amount="money(row.amount)"
      :share="formatShare(shares[i]!, row.amount)"
      :ratio="chartRatio(row.amount, total)"
      :color="look(row)?.color"
      v-bind="change(row)"
      :opens="!!row.id"
      @open="emit('open', row)"
    >
      <CategoryDot :icon="look(row)?.icon" :color="look(row)?.color" :name="look(row)?.name" />
    </RankedRow>
  </ul>
  <div v-if="rows.length > limit" class="ranking-foot">
    <span class="muted small tabular">
      <template v-if="rest.length">
        {{ rest.length === 1 ? 'Otra' : `Otras ${rest.length}` }} · {{ money(sum(rest)) }}
      </template>
    </span>
    <button type="button" class="link-button" :aria-expanded="all" @click="all = !all">
      {{ all ? 'Ver menos' : 'Ver todo' }}
    </button>
  </div>
</template>
