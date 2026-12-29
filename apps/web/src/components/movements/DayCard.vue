<script setup lang="ts">
import { computed, ref } from 'vue'
import { ChevronDown, Scale } from '@lucide/vue'
import { useHideBalances } from '../../composables/useHideBalances'
import type { Account } from '../../lib/accounts'
import type { Category } from '../../lib/categories'
import { dayLabel } from '../../lib/format'
import { dayEntries, formatNet, type DayGroup } from '../../lib/movementView'
import type { Movement } from '../../lib/transactions'
import MovementRow from '../MovementRow.vue'

// Un día: su nombre, lo que sumó y sus movimientos. Con un solo movimiento el neto repetiría su importe,
// y si al día le faltan movimientos por cargar sería otro: en los dos casos no se dice.
const props = defineProps<{
  group: DayGroup
  complete: boolean
  categories: Map<string, Category>
  accounts: Map<string, Account>
  /** En la lista de una sola cuenta no hace falta repetirla. */
  withoutAccount?: boolean
  /** Junto a un total oculto, tampoco se dice lo que lo suma. */
  hidden?: boolean
}>()
const emit = defineEmits<{ open: [movement: Movement] }>()

const { amountsHidden } = useHideBalances()
const masked = computed(() => props.hidden || amountsHidden.value)

const entries = computed(() => dayEntries(props.group.items))
const net = computed(() =>
  props.complete && props.group.counted > 1 && !masked.value ? formatNet(props.group.net) : '',
)
const category = (movement: Movement) =>
  movement.category_id ? props.categories.get(movement.category_id) : undefined
const openAdjustments = ref(false)
</script>

<template>
  <div class="day-group">
    <h2 class="day-head">
      <span>{{ dayLabel(group.day) }}</span>
      <span v-if="net" class="tabular muted">{{ net }}</span>
    </h2>
    <ul class="movement-list">
      <template v-for="entry in entries">
        <li v-if="'movement' in entry" :key="entry.movement.id">
          <MovementRow
            :movement="entry.movement"
            :category="category(entry.movement)"
            :accounts="accounts"
            :without-account="withoutAccount"
            :hidden="hidden"
            @open="emit('open', entry.movement)"
          />
        </li>
        <li v-else :key="`adjustments-${entry.adjustments.id}`">
          <button
            type="button"
            class="movement-row"
            :aria-expanded="openAdjustments"
            @click="openAdjustments = !openAdjustments"
          >
            <span class="category-dot plain-dot" aria-hidden="true"><Scale :size="20" /></span>
            <span class="movement-text">
              <span class="movement-title">Ajustes de saldo</span>
              <span class="movement-sub">{{ entry.adjustments.caption }}</span>
            </span>
            <span class="movement-side">
              <span class="movement-amount tabular">{{
                masked ? '••••' : formatNet(entry.adjustments.net)
              }}</span>
            </span>
            <ChevronDown
              class="row-chevron"
              :class="{ 'is-open': openAdjustments }"
              :size="18"
              aria-hidden="true"
            />
          </button>
          <div class="fold" :class="{ 'is-open': openAdjustments }" :inert="!openAdjustments">
            <ul class="adjustments">
              <li v-for="movement in entry.adjustments.items" :key="movement.id">
                <MovementRow
                  :movement="movement"
                  :accounts="accounts"
                  :without-account="withoutAccount"
                  :hidden="hidden"
                  @open="emit('open', movement)"
                />
              </li>
            </ul>
          </div>
        </li>
      </template>
    </ul>
  </div>
</template>
