<script setup lang="ts">
import { computed } from 'vue'
import { formatAmount } from '../../lib/money'
import type { MovementPage } from '../../lib/transactions'

// Cuánto suman los movimientos: los del mes, con la lista entera a la vista, o los que cumplen los
// filtros puestos. Salen de los totales del servidor, no de lo cargado. Las transferencias no suman: el
// dinero solo cambió de cuenta.
const props = defineProps<{
  count: number
  summary: MovementPage['summary']
  /** La moneda del espacio, que va primero. */
  currency: string
  /** De qué son los totales («Diciembre»); sin él, son los del filtro. */
  title?: string
  hidden: boolean
}>()
const emit = defineEmits<{ month: []; clear: [] }>()

const rows = computed(() =>
  [...props.summary].sort(
    (a, b) => Number(b.currency === props.currency) - Number(a.currency === props.currency),
  ),
)
const amounts = (key: 'income_minor' | 'expense_minor') =>
  rows.value
    .filter((row) => BigInt(row[key]) !== 0n)
    .map((row) => (props.hidden ? '••••' : formatAmount(row[key], row.currency)))
    .join(' · ')
const spent = computed(() => amounts('expense_minor'))
const earned = computed(() => amounts('income_minor'))
const many = computed(() =>
  props.count === 0
    ? 'Sin movimientos'
    : props.count === 1
      ? '1 movimiento'
      : `${new Intl.NumberFormat('es-HN').format(props.count)} movimientos`,
)
</script>

<template>
  <section class="movement-totals" aria-label="Totales">
    <button
      v-if="title"
      type="button"
      class="totals-title"
      :aria-label="`${title}: ${many}. Ver solo estos movimientos`"
      @click="emit('month')"
    >
      <strong>{{ title }}</strong>
      <span class="muted small">{{ many }}</span>
    </button>
    <div v-else class="totals-title">
      <strong role="status">{{ many }}</strong>
      <button type="button" class="link-button totals-clear" @click="emit('clear')">
        Quitar filtros
      </button>
    </div>
    <dl v-if="spent || earned">
      <div v-if="spent">
        <dt>Salió</dt>
        <dd class="tabular">{{ spent }}</dd>
      </div>
      <div v-if="earned">
        <dt>Entró</dt>
        <dd class="tabular is-income">{{ earned }}</dd>
      </div>
    </dl>
  </section>
</template>
