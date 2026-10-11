<script setup lang="ts">
import { Search } from '@lucide/vue'
import MovementRow from '../MovementRow.vue'
import { categories, sampleMovement } from './sample'

// «Movimientos» con datos de ejemplo: lista por día, un movimiento anulado y el aviso «Deshacer».
const entry = (...args: Parameters<typeof sampleMovement>) => ({
  movement: sampleMovement(...args),
  category: args[1],
})
const today = [
  entry('1', categories.market, 'Supermercado', '-125000', 'Efectivo'),
  entry('2', categories.coffee, '', '-4500', 'Efectivo'),
  entry('3', categories.taxi, 'Taxi al trabajo', '-8000', 'Efectivo', 0, true),
]
const yesterday = [
  entry('4', categories.salary, 'Pago quincenal', '1400000', 'Banco', 1),
  entry('5', categories.fuel, 'Tanque lleno', '-60000', 'Tarjeta', 1),
]
</script>

<template>
  <figure class="shot" aria-hidden="true" inert>
    <div class="search-field wide">
      <Search :size="18" />
      <span class="shot-placeholder">Buscar por nota, categoría o cuenta</span>
    </div>
    <div class="chip-row shot-chips">
      <span class="chip is-selected">Todos</span>
      <span class="chip">Gastos</span>
      <span class="chip">Ingresos</span>
    </div>
    <h2 class="day-head"><span>Hoy</span><span class="tabular muted">−L 1,295.00</span></h2>
    <ul class="movement-list">
      <li v-for="row in today" :key="row.movement.id">
        <MovementRow :movement="row.movement" :category="row.category" />
      </li>
    </ul>
    <h2 class="day-head"><span>Ayer</span><span class="tabular muted">+L 13,400.00</span></h2>
    <ul class="movement-list">
      <li v-for="row in yesterday" :key="row.movement.id">
        <MovementRow :movement="row.movement" :category="row.category" />
      </li>
    </ul>
    <div class="shot-toast">
      <span>Movimiento anulado.</span>
      <strong>Deshacer</strong>
    </div>
  </figure>
</template>
