<script setup lang="ts">
import { computed } from 'vue'
import type { Category } from '../../lib/categories'
import { movementCount } from '../../lib/categoryRules'
import { formatAmount } from '../../lib/money'
import type { CategoryTotal } from '../../lib/statistics'
import CategoryDot from '../CategoryDot.vue'

// Una categoría y lo que lleva este mes. Sin `category` es lo que se anotó sin ninguna: no hay nada que
// abrir.
const props = defineProps<{
  category?: Category
  /** Un renglón por moneda; delante, la que va en grande. */
  totals: CategoryTotal[]
  hidden: boolean
  current?: boolean
}>()
defineEmits<{ open: [] }>()

const count = computed(() => props.totals.reduce((sum, row) => sum + row.count, 0))
const detail = computed(() =>
  [
    props.category?.archived_at ? 'Archivada' : '',
    count.value ? movementCount(count.value) : '',
    // Lo de otra moneda no se suma: se dice aparte.
    ...(props.hidden
      ? []
      : props.totals.slice(1).map((row) => `más ${formatAmount(row.amount, row.currency)}`)),
  ]
    .filter(Boolean)
    .join(' · '),
)
</script>

<template>
  <component
    :is="category ? 'button' : 'div'"
    v-bind="category ? { type: 'button' } : {}"
    class="account-main"
    :class="{ 'is-archived': category?.archived_at, 'is-current': current }"
    :aria-current="current || undefined"
    @click="category && $emit('open')"
  >
    <CategoryDot :icon="category?.icon" :color="category?.color" :name="category?.name" />
    <span class="movement-text">
      <span class="movement-title">{{ category?.name ?? 'Sin categoría' }}</span>
      <span v-if="detail" class="movement-sub tabular">{{ detail }}</span>
    </span>
    <span v-if="totals[0]" class="movement-amount tabular">{{
      hidden ? '••••' : formatAmount(totals[0].amount, totals[0].currency)
    }}</span>
  </component>
</template>
