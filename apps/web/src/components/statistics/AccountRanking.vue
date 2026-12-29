<script setup lang="ts">
import { computed } from 'vue'
import type { Account } from '../../lib/accounts'
import { accountDisplayColor } from '../../lib/accountStyle'
import { chartRatio, formatShare, wholePercents } from '../../lib/chartMath'
import type { CurrencyTotals } from '../../lib/statistics'
import AccountDot from '../AccountDot.vue'
import RankedRow from './RankedRow.vue'

// De qué cuentas salió (o a cuáles entró) el dinero del período. Las archivadas también cuentan: su
// dinero está en el total.
const props = defineProps<{
  accounts: Account[]
  totals: Map<string, CurrencyTotals | undefined>
  kind: 'expense' | 'income'
  /** Lo que suma el período, para lo que no sea de ninguna de las cuentas. */
  total: bigint
  money: (value: bigint) => string
}>()
const emit = defineEmits<{ open: [account: Account] }>()

const rows = computed(() => {
  const known = props.accounts
    .map((account) => ({
      account: account as Account | null,
      amount: props.totals.get(account.id)?.[props.kind] ?? 0n,
    }))
    .filter((row) => row.amount > 0n)
    .sort((a, b) => (a.amount === b.amount ? 0 : a.amount < b.amount ? 1 : -1))
  const rest = props.total - known.reduce((sum, row) => sum + row.amount, 0n)
  return rest > 0n ? [...known, { account: null, amount: rest }] : known
})
const whole = computed(() => rows.value.reduce((sum, row) => sum + row.amount, 0n))
const shares = computed(() => wholePercents(rows.value.map((row) => row.amount)))
</script>

<template>
  <ul class="ranking">
    <RankedRow
      v-for="({ account, amount }, i) in rows"
      :key="account?.id ?? 'rest'"
      :index="i"
      :name="
        account ? `${account.name}${account.archived_at ? ' (archivada)' : ''}` : 'Otras cuentas'
      "
      :amount="money(amount)"
      :share="formatShare(shares[i]!, amount)"
      :ratio="chartRatio(amount, whole)"
      :color="account ? accountDisplayColor(account.kind, account.color) : null"
      :opens="!!account"
      @open="account && emit('open', account)"
    >
      <AccountDot :kind="account?.kind ?? 'other'" :icon="account?.icon" :color="account?.color" />
    </RankedRow>
  </ul>
</template>
