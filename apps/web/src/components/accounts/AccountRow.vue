<script setup lang="ts">
import { computed } from 'vue'
import type { Account } from '../../lib/accounts'
import {
  accountBalance,
  accountCardPaint,
  accountDisplayIcon,
  accountKindStyle,
} from '../../lib/accountStyle'
import { formatAmount } from '../../lib/money'

// Una cuenta en la lista: su tarjeta en miniatura, su nombre y su saldo. Tocarla la abre.
const props = defineProps<{ account: Account; hidden: boolean; current?: boolean }>()
defineEmits<{ open: [] }>()

const paint = computed(() => accountCardPaint(props.account))
const kind = computed(() => accountKindStyle(props.account.kind).short)
/** «Efectivo» en una cuenta «Efectivo» no añade nada. */
const subtitle = computed(() =>
  kind.value.toLowerCase() === props.account.name.trim().toLowerCase() ? '' : kind.value,
)
const amount = computed(() => accountBalance(props.account, props.hidden).amount)
/** Con los saldos ocultos tampoco se delata que hay una deuda. */
const debt = computed(
  () =>
    props.account.kind === 'credit' && BigInt(props.account.balance_minor) < 0n && !props.hidden,
)
</script>

<template>
  <button
    type="button"
    class="account-main"
    :class="{ 'is-archived': account.archived_at, 'is-current': current }"
    :aria-current="current || undefined"
    @click="$emit('open')"
  >
    <span
      class="account-thumb"
      :style="{ '--card': paint.base, '--card-end': paint.end, '--card-ink': paint.ink }"
      aria-hidden="true"
    >
      <component :is="accountDisplayIcon(account.kind, account.icon)" :size="16" />
    </span>
    <span class="movement-text">
      <span class="movement-title">{{ account.name }}</span>
      <span v-if="subtitle" class="movement-sub">{{ subtitle }}</span>
    </span>
    <span class="movement-side">
      <span v-if="debt" class="movement-sub">Debes</span>
      <span class="movement-amount tabular" :class="{ 'is-negative': amount < 0n && !hidden }">{{
        hidden ? '••••' : formatAmount(amount, account.currency)
      }}</span>
    </span>
  </button>
</template>
