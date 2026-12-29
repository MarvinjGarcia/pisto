<script setup lang="ts">
import { CheckCheck } from '@lucide/vue'
import type { PendingMovement } from '../../lib/inbox'
import type { PendingDraft } from '../../lib/pendingDraft'
import PendingRow from '../inbox/PendingRow.vue'
import { accounts, categories, daysAgo } from './sample'
import SampleFrame from './SampleFrame.vue'

// «Por confirmar» con datos de ejemplo: dos avisos listos y uno al que le falta la cuenta.
const notice = (
  provider: string,
  instrument: string,
  note: string,
  amount: string,
  categoryId: string,
  accountId = '',
): { item: PendingMovement; draft: PendingDraft } => ({
  item: {
    id: instrument,
    provider,
    kind: 'expense',
    amount_minor: '0',
    currency: 'HNL',
    occurred_at: daysAgo().toISOString(),
    description: note,
    instrument,
    suggested_account_id: null,
    duplicate: null,
    related_id: null,
  },
  draft: {
    kind: 'expense',
    amount,
    occurred: daysAgo(),
    note,
    accountId,
    destinationId: '',
    categoryId,
    guessed: true,
    shared: false,
  },
})
const notices = [
  notice('bac', '4821', 'Supermercado', '865.4', 'market', 'card'),
  notice('promerica', '1190', 'Gasolinera', '900', 'fuel', 'bank'),
  notice('atlantida', '0375', 'Farmacia', '320', 'health'),
]
</script>

<template>
  <SampleFrame>
    <p class="pending-hint small">A 1 le falta la cuenta o la categoría.</p>
    <div class="day-group">
      <h2 class="day-head">Hoy</h2>
      <ul class="movement-list">
        <li
          v-for="({ item, draft }, index) in notices"
          :key="item.id"
          class="shot-in"
          :style="{ '--n': index }"
        >
          <PendingRow
            :item="item"
            :draft="draft"
            :account="accounts.get(draft.accountId)"
            :category="categories.get(draft.categoryId)"
            :related="false"
            :busy="false"
            :current="false"
          />
        </li>
      </ul>
    </div>
    <span class="btn btn-primary btn-large shot-up"
      ><CheckCheck :size="20" /> Confirmar 2 listos</span
    >
  </SampleFrame>
</template>
