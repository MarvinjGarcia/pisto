<script setup lang="ts">
import { computed } from 'vue'
import { ArrowLeftRight, Copy, Shapes, Wallet } from '@lucide/vue'
import type { Account } from '../../lib/accounts'
import type { Category } from '../../lib/categories'
import { providerName, sourceOf, type PendingMovement } from '../../lib/inbox'
import { formatAmount, typedMinor } from '../../lib/money'
import { missingOf, similarTo, type PendingDraft } from '../../lib/pendingDraft'
import AccountMark from '../AccountMark.vue'
import CategoryDot from '../CategoryDot.vue'

// Un aviso en la lista: qué pasó, de dónde vino y lo que falta para confirmarlo.
const props = defineProps<{
  item: PendingMovement
  draft: PendingDraft
  account?: Account
  category?: Category
  /** Otro aviso de la lista puede ser del mismo pago. */
  related: boolean
  busy: boolean
  /** Es el que se está revisando al lado. */
  current: boolean
}>()
defineEmits<{ open: [] }>()

const transfer = computed(() => props.draft.kind === 'transfer')
const missing = computed(() => missingOf(props.draft))
const amount = computed(() => {
  const minor = typedMinor(props.draft.amount) ?? 0n
  return formatAmount(props.draft.kind === 'expense' ? -minor : minor, props.item.currency, {
    signed: !transfer.value,
  })
})
const detail = computed(
  () =>
    missing.value ||
    (transfer.value
      ? 'Transferencia'
      : `${props.category?.name}${props.draft.guessed ? ' · sugerida' : ''}`),
)
const warning = computed(() =>
  props.item.duplicate
    ? `¿Ya lo anotaste? Se parece a ${similarTo(props.item.duplicate)}`
    : props.related
      ? 'Otro aviso tiene el mismo importe. Puede ser el mismo pago'
      : '',
)
const symbol = computed(() =>
  transfer.value ? ArrowLeftRight : props.draft.accountId ? Shapes : Wallet,
)
</script>

<template>
  <button
    type="button"
    class="movement-row pending-row"
    :class="{ 'is-current': current }"
    :aria-current="current || undefined"
    :disabled="busy"
    @click="$emit('open')"
  >
    <Transition name="mini-swap" mode="out-in">
      <span v-if="busy" key="busy" class="category-dot plain-dot">
        <span class="spinner" role="status" aria-label="Guardando" />
      </span>
      <span
        v-else-if="missing || transfer"
        :key="missing"
        class="category-dot plain-dot"
        :class="{ 'is-missing': missing }"
        aria-hidden="true"
      >
        <component :is="symbol" :size="19" />
      </span>
      <CategoryDot
        v-else
        :key="category?.id"
        :icon="category?.icon"
        :color="category?.color"
        :name="category?.name"
      />
    </Transition>
    <span class="movement-text">
      <span class="movement-title">{{ draft.note.trim() || providerName(item) }}</span>
      <span class="movement-sub" :class="{ 'is-missing': missing }"
        >{{ sourceOf(item) }}<span class="pending-dot"> · </span
        ><span class="pending-what">{{ detail }}</span></span
      >
      <span v-if="warning" class="pending-warning">
        <Copy :size="13" aria-hidden="true" />{{ warning }}
      </span>
    </span>
    <span class="movement-side">
      <span class="movement-amount tabular" :class="{ 'is-income': draft.kind === 'income' }">{{
        amount
      }}</span>
      <span v-if="account" class="movement-sub movement-account">
        <AccountMark :account="account" />
        <span>{{ account.name }}</span>
      </span>
    </span>
  </button>
</template>
