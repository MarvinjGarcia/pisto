<script setup lang="ts">
import { computed } from 'vue'
import { ChevronRight, MailCheck } from '@lucide/vue'
import { useHideBalances } from '../../composables/useHideBalances'
import { formatAmount } from '../../lib/money'
import { useInboxStore } from '../../stores/inbox'

// «3 movimientos por confirmar»: en ámbar, lo que espera algo de la persona sin ser un error. Sin
// ninguno no ocupa lugar.
const props = defineProps<{ compact?: boolean }>()
const inbox = useInboxStore()
const { hidden } = useHideBalances()
const what = computed(() => (props.compact ? 'aviso del banco' : 'movimiento'))
const title = computed(() =>
  inbox.count === 1
    ? `1 ${what.value} por confirmar`
    : `${inbox.count} ${what.value.replace(/^\w+/, '$&s')} por confirmar`,
)
/** Lo que suman los gastos, en la moneda del primero. */
const detail = computed(() => {
  const expenses = (inbox.items ?? []).filter((item) => item.kind === 'expense')
  const currency = expenses[0]?.currency
  if (!currency) return 'Llegaron de tus avisos del banco'
  const total = expenses
    .filter((item) => item.currency === currency)
    .reduce((sum, item) => sum + BigInt(item.amount_minor), 0n)
  return `${hidden.value ? '••••' : formatAmount(total, currency)} en gastos, de tus avisos del banco`
})
</script>

<template>
  <Transition name="pending-ready">
    <RouterLink v-if="inbox.count" class="attention pending-banner" to="/dashboard/pending">
      <MailCheck :size="22" aria-hidden="true" />
      <span>
        <strong>{{ title }}</strong>
        <span v-if="!compact" class="small tabular">{{ detail }}</span>
      </span>
      <ChevronRight :size="19" aria-hidden="true" />
    </RouterLink>
  </Transition>
</template>
