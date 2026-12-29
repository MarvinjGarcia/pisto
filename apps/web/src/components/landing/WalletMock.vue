<script setup lang="ts">
import { computed } from 'vue'
import { ChevronUp } from '@lucide/vue'
import { monthName } from '../../lib/dateRanges'
import { formatDay } from '../../lib/format'
import { formatAmount } from '../../lib/money'
import MovementRow from '../MovementRow.vue'
import BalanceFigure from '../ui/BalanceFigure.vue'
import WalletStack from '../wallet/WalletStack.vue'
import { accounts, categories, sampleMovement, total, wallet } from './sample'

// La Billetera con datos de ejemplo: el total, lo que queda del mes, el mazo de tarjetas y lo último de
// la que va delante. `spent`: ya se guardó el café del teléfono.
const props = defineProps<{ spent: boolean }>()
const coffee = 4500n
const spending = computed(() => (props.spent ? coffee : 0n))
const cards = computed(() =>
  wallet.map((card) =>
    card.id === 'cash'
      ? { ...card, balance_minor: String(BigInt(card.balance_minor) - spending.value) }
      : card,
  ),
)
const recent = [
  sampleMovement('market', 'Súper', '-125000', 'cash'),
  sampleMovement('taxi', 'Taxi al trabajo', '-8000', 'cash', 1),
]
/** Siempre dos: el café entra arriba y el más viejo sale, sin que la portada cambie de alto. */
const rows = computed(() =>
  props.spent ? [sampleMovement('coffee', '', String(-coffee), 'cash'), recent[0]!] : recent,
)
const now = new Date()
</script>

<template>
  <figure class="mock" aria-hidden="true" inert>
    <div class="home-total">
      <p class="muted">Tienes en total</p>
      <BalanceFigure :minor="total - spending" currency="HNL" :hidden="false" />
      <span class="month-pill tabular">
        <ChevronUp :size="16" />
        Te quedan {{ formatAmount(990000n - spending, 'HNL') }} de {{ monthName(now) }}
      </span>
    </div>
    <WalletStack
      :accounts="cards"
      front="cash"
      currency="HNL"
      :hidden="false"
      :month="formatDay(now).replace(/^\d+\s/, '')"
      :flow="{ income: 0n, expense: 176000n + spending }"
      action="Transferir"
      :archived="[]"
      :can-create="false"
    />
    <TransitionGroup name="row" tag="ul" class="movement-list">
      <li v-for="movement in rows" :key="movement.id">
        <MovementRow
          :movement="movement"
          :category="categories.get(movement.category_id!)"
          :accounts="accounts"
          without-account
        />
      </li>
    </TransitionGroup>
  </figure>
</template>
