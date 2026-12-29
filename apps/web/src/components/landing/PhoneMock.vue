<script setup lang="ts">
import { computed } from 'vue'
import { CalendarDays, ChevronDown, ListPlus, Pencil, X } from '@lucide/vue'
import { formatAmount } from '../../lib/money'
import AccountCards from '../movements/AccountCards.vue'
import AmountField from '../movements/AmountField.vue'
import CategoryTiles from '../movements/CategoryTiles.vue'
import SegmentedControl from '../ui/SegmentedControl.vue'
import { expenses, wallet } from './sample'

// Un teléfono con la hoja de Registrar, a su tamaño natural y reducida: así se ve como una captura.
// `step`: cuántos de los cuatro toques van.
const props = defineProps<{ step: number }>()
const amount = computed(() => ['', '4', '45'][props.step] ?? '45')
// Las dos que caben enteras: la tercera quedaría cortada por el borde.
const cards = [...wallet].reverse().slice(0, 2)
const kinds = [
  { value: 'expense', label: 'Gasto' },
  { value: 'income', label: 'Ingreso' },
  { value: 'transfer', label: 'Transferir' },
] as const
const preview = computed(() =>
  amount.value
    ? { text: `Quedan ${formatAmount(324000n - BigInt(amount.value) * 100n, 'HNL')}` }
    : null,
)
</script>

<template>
  <figure class="phone" aria-hidden="true" inert>
    <div class="phone-body">
      <div class="phone-screen">
        <div class="phone-scale">
          <div class="phone-status"><span>9:41</span><span class="phone-camera" /></div>
          <div class="phone-sheet">
            <div class="entry-head">
              <SegmentedControl
                model-value="expense"
                :options="kinds"
                label="Tipo"
                name="sample-kind"
              />
              <span class="icon-button"><ListPlus :size="21" /></span>
              <span class="icon-button"><X :size="20" /></span>
            </div>
            <div class="entry-body">
              <div class="entry-amount">
                <AmountField id="sample-amount" :model-value="amount" currency="HNL" />
              </div>
              <div class="entry-pills">
                <span class="form-pill">
                  <CalendarDays :size="16" /> Hoy <ChevronDown :size="15" />
                </span>
                <span class="form-pill note-pill"><Pencil :size="15" /> Nota</span>
              </div>
              <AccountCards
                model-value="cash"
                :accounts="cards"
                label="Cuenta"
                name="sample-account"
                :preview="preview"
                :hidden="false"
              />
              <CategoryTiles
                :model-value="step > 2 ? 'coffee' : ''"
                :categories="expenses"
                :class="{ 'is-tapped': step === 3 }"
              />
            </div>
            <div class="entry-foot">
              <div class="entry-actions">
                <span class="btn btn-outline">Y otro</span>
                <span class="btn btn-primary" :class="{ 'is-tapped': step === 4 }">Guardar</span>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  </figure>
</template>
