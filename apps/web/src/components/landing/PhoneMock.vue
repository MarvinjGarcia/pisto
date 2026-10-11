<script setup lang="ts">
import { Search, X } from '@lucide/vue'
import CategoryDot from '../CategoryDot.vue'
import { categories } from './sample'

// Un teléfono con la hoja de «Nuevo movimiento» ya rellena. Es la misma interfaz que usa la web
// (mismas clases), dibujada a su tamaño natural y reducida: así se ve como una captura real.
// Decorativa: oculta a la tecnología de apoyo y sin foco.
const chips = [
  { name: 'Mercado', category: categories.market, selected: true },
  { name: 'Café', category: categories.coffee },
  { name: 'Gasolina', category: categories.fuel },
  { name: 'Taxi', category: categories.taxi },
]
</script>

<template>
  <figure class="phone" aria-hidden="true" inert>
    <div class="phone-body">
      <div class="phone-screen">
        <div class="phone-scale">
          <div class="phone-status"><span>9:41</span><span class="phone-camera" /></div>
          <div class="phone-sheet">
            <div class="sheet-head">
              <span class="sheet-title">Nuevo movimiento</span>
              <span class="icon-button"><X :size="20" /></span>
            </div>
            <fieldset class="segmented">
              <label class="is-selected">Gasto</label>
              <label>Ingreso</label>
              <label>Transferencia</label>
            </fieldset>
            <div class="amount-row">
              <span class="amount-symbol">L</span>
              <input class="amount-input tabular" value="125.50" readonly tabindex="-1" />
            </div>
            <p class="amount-echo muted tabular">HNL 125.50</p>
            <div class="search-field">
              <Search :size="18" />
              <span class="shot-placeholder">Buscar categoría</span>
            </div>
            <p class="group-label">Más usadas</p>
            <div class="chip-row">
              <span
                v-for="chip in chips"
                :key="chip.name"
                class="chip"
                :class="{ 'is-selected': chip.selected }"
              >
                <CategoryDot :icon="chip.category.icon" :color="chip.category.color" :size="24" />
                {{ chip.name }}
              </span>
            </div>
            <div class="chip-row">
              <span class="chip is-selected">Hoy</span>
              <span class="chip">Ayer</span>
              <span class="chip">Otra fecha</span>
            </div>
            <label class="field">
              <span>Cuenta</span>
              <select disabled tabindex="-1">
                <option>Efectivo · HNL</option>
              </select>
            </label>
            <span class="btn btn-ghost btn-small align-start">+ Añadir nota</span>
            <div class="sheet-actions">
              <span class="btn btn-primary">Guardar</span>
              <span class="btn btn-ghost">Guardar y añadir otro</span>
            </div>
          </div>
        </div>
      </div>
    </div>
  </figure>
</template>
