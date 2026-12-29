<script setup lang="ts">
import { onBeforeUnmount, onMounted, ref } from 'vue'
import { prefersReducedMotion } from '../../composables/useCountUp'
import BiteCoin from './BiteCoin.vue'
import PhoneMock from './PhoneMock.vue'
import WalletMock from './WalletMock.vue'

// La portada, con la interfaz real: en el teléfono se anota un café en cuatro toques (4, 5, Café y
// Guardar) y el importe cae sobre su tarjeta en la billetera. Pasa una vez. Sin movimiento, o sin sitio
// para el teléfono, se ve la hoja ya rellena y la billetera como estaba.
const step = ref(3)
const timers: ReturnType<typeof setTimeout>[] = []
onMounted(() => {
  if (prefersReducedMotion() || !window.matchMedia?.('(min-width: 561px)').matches) return
  step.value = 0
  ;[1700, 2100, 2900, 3900].forEach((wait, index) =>
    timers.push(setTimeout(() => (step.value = index + 1), wait)),
  )
})
onBeforeUnmount(() => timers.forEach(clearTimeout))
</script>

<template>
  <div class="hero-art">
    <BiteCoin class="hero-coin" />
    <WalletMock :spent="step === 4" />
    <PhoneMock :step="step" />
    <p class="scribble hero-scribble" aria-hidden="true">
      <span>cuatro toques y listo</span>
      <svg viewBox="0 0 110 70" width="110" height="70" focusable="false">
        <path d="M6 8 C 38 2, 82 20, 94 54" />
        <path d="M80 44 L 95 58 L 100 38" />
      </svg>
    </p>
  </div>
</template>
