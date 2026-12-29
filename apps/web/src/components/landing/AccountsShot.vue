<script setup lang="ts">
import BalanceFigure from '../ui/BalanceFigure.vue'
import WalletStack from '../wallet/WalletStack.vue'
import { apart, total, wallet } from './sample'
import SampleFrame from './SampleFrame.vue'

// Las cuentas con datos de ejemplo: al verse, el mazo se abre en las que suman al total y las que van
// aparte, por ser de otra moneda o porque así se quiso.
const cards = [...wallet].reverse().concat(apart)
</script>

<template>
  <SampleFrame v-slot="{ seen }">
    <div class="home-total">
      <p class="muted">Tienes en total</p>
      <BalanceFigure :key="String(seen)" :minor="total" currency="HNL" :hidden="false" />
    </div>
    <div class="shot-wallet">
      <WalletStack
        :expanded="seen"
        :accounts="cards"
        front="cash"
        currency="HNL"
        :hidden="false"
        month=""
        :archived="[]"
        :can-create="false"
      />
    </div>
  </SampleFrame>
</template>
