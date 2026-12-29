<script setup lang="ts">
import { ChevronDown, Search, X } from '@lucide/vue'
import { formatAmount } from '../../lib/money'
import { groupByDay } from '../../lib/movementView'
import DayCard from '../movements/DayCard.vue'
import { accounts, categories, sampleMovement } from './sample'
import SampleFrame from './SampleFrame.vue'

// «Movimientos» con datos de ejemplo: los filtros, una tarjeta por día y el aviso de lo recién guardado, con «Deshacer».
const days = groupByDay([
  sampleMovement('coffee', '', '-4500', 'cash'),
  sampleMovement('market', 'Súper', '-125000', 'cash'),
  sampleMovement('salary', 'Quincena', '1400000', 'bank', 1),
  sampleMovement('fuel', 'Tanque lleno', '-90000', 'card', 1),
])
</script>

<template>
  <SampleFrame>
    <div class="filter-track">
      <span class="filter-search-open"><Search :size="18" /></span>
      <span class="filter-chip is-set">
        <span class="filter-open"><span>Este mes</span></span>
        <span class="filter-clear"><X :size="16" /></span>
      </span>
      <span v-for="name in ['Tipo', 'Cuenta', 'Categoría']" :key="name" class="filter-chip">
        <span class="filter-open">{{ name }} <ChevronDown :size="16" /></span>
      </span>
    </div>
    <DayCard
      v-for="(group, index) in days"
      :key="index"
      class="shot-in"
      :style="{ '--n': index }"
      :group="group"
      complete
      :categories="categories"
      :accounts="accounts"
    />
    <div class="toast shot-toast">
      <span class="toast-text">Gasto de {{ formatAmount(4500n, 'HNL') }} en Efectivo</span>
      <span class="toast-action">Deshacer</span>
    </div>
  </SampleFrame>
</template>
