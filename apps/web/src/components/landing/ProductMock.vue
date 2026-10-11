<script setup lang="ts">
import { Eye } from '@lucide/vue'
import BalanceFigure from '../ui/BalanceFigure.vue'
import DailyBars from '../charts/DailyBars.vue'
import MovementRow from '../MovementRow.vue'
import { categories, sampleMovement } from './sample'

// La maqueta de la landing es la propia interfaz con datos de ejemplo (nada real): los mismos
// componentes que usa «Inicio». Es decorativa — el texto de la página ya cuenta lo mismo — y
// por eso va oculta a la tecnología de apoyo y sin foco.
const rows = [
  {
    category: categories.market,
    movement: sampleMovement('a', categories.market, 'Supermercado', '-125000', 'Efectivo'),
  },
  {
    category: categories.salary,
    movement: sampleMovement('b', categories.salary, 'Pago quincenal', '2800000', 'Banco'),
  },
  {
    category: categories.coffee,
    movement: sampleMovement('c', categories.coffee, '', '-4500', 'Efectivo'),
  },
]
// Gasto diario de ejemplo (en centavos): días tranquilos, un par de picos y un hoy modesto.
const spend = [
  42, 0, 18, 65, 12, 0, 88, 30, 22, 0, 54, 16, 0, 120, 28, 35, 0, 47, 20, 0, 76, 14, 33, 0, 61, 25,
  0, 90, 38, 52,
].map((v) => BigInt(v) * 1000n)
</script>

<template>
  <figure class="mock" aria-hidden="true" inert>
    <div class="mock-card">
      <div class="mock-head">
        <span class="muted">Saldo total</span>
        <span class="mock-icon"><Eye :size="18" /></span>
      </div>
      <BalanceFigure :minor="2438050n" currency="HNL" :hidden="false" />
      <p class="balance-delta is-up mock-delta">↑ L 2,441.00 en 30 días</p>
      <DailyBars
        :values="spend"
        caption="Gasto diario · últimos 30 días"
        :caption-at="() => ''"
        label="Gasto diario de ejemplo"
      />
      <ul class="movement-list mock-list">
        <li v-for="(row, index) in rows" :key="row.movement.id" :style="{ '--n': index }">
          <MovementRow :movement="row.movement" :category="row.category" />
        </li>
      </ul>
    </div>
  </figure>
</template>
