<script setup lang="ts">
import { computed } from 'vue'
import { ArrowLeftRight, Flag, Scale } from '@lucide/vue'
import type { Account } from '../lib/accounts'
import type { Category } from '../lib/categories'
import { useHideBalances } from '../composables/useHideBalances'
import {
  isBalanceAdjustment,
  movementAccount,
  movementAmount,
  movementSubtitle,
  movementTitle,
} from '../lib/movementView'
import type { Movement } from '../lib/transactions'
import AccountMark from './AccountMark.vue'
import CategoryDot from './CategoryDot.vue'

// Una fila: qué fue y su categoría a la izquierda; cuánto y de qué cuenta, a la derecha.
const props = defineProps<{
  movement: Movement
  category?: Category
  /** Todas las cuentas, para pintar la suya. */
  accounts?: Map<string, Account>
  /** En la lista de una sola cuenta no hace falta repetirla. */
  withoutAccount?: boolean
  hidden?: boolean
}>()
defineEmits<{ open: [] }>()
const { amountsHidden } = useHideBalances()
const masked = computed(() => props.hidden || amountsHidden.value)
const income = computed(() => props.movement.kind === 'income' && !props.movement.deleted_at)
const cancelled = computed(() => !!props.movement.deleted_at)
/** El símbolo de lo que no lleva categoría. */
const symbol = computed(() =>
  props.movement.kind === 'transfer'
    ? ArrowLeftRight
    : props.movement.kind === 'opening_balance'
      ? Flag
      : isBalanceAdjustment(props.movement)
        ? Scale
        : null,
)
const subtitle = computed(() => movementSubtitle(props.movement))
const account = computed(() => (props.withoutAccount ? undefined : movementAccount(props.movement)))
</script>

<template>
  <button
    type="button"
    class="movement-row"
    :class="{ 'is-cancelled': cancelled }"
    @click="$emit('open')"
  >
    <span v-if="symbol" class="category-dot plain-dot" aria-hidden="true">
      <component :is="symbol" :size="20" />
    </span>
    <CategoryDot v-else :icon="category?.icon" :color="category?.color" :name="category?.name" />
    <span class="movement-text">
      <span class="movement-title">{{ movementTitle(movement) }}</span>
      <span v-if="subtitle" class="movement-sub">{{ subtitle }}</span>
    </span>
    <span class="movement-side">
      <span class="movement-amount tabular" :class="{ 'is-income': income && !masked }">
        {{ masked ? '••••' : movementAmount(movement) }}
      </span>
      <span v-if="account" class="movement-sub movement-account">
        <AccountMark :account="accounts?.get(account.account_id)" />
        <span>{{ account.account_name }}</span>
      </span>
    </span>
  </button>
</template>
