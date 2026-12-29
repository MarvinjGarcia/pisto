<script setup lang="ts">
import { onBeforeUnmount, onMounted, ref } from 'vue'
import { prefersReducedMotion } from '../../composables/useCountUp'
import PhoneMock from './PhoneMock.vue'
import WalletMock from './WalletMock.vue'

// La portada, con la interfaz real: en el teléfono se anota un café en cuatro toques (4, 5, Café y
// Guardar) y el importe cae sobre su tarjeta en la billetera. Pasa una vez. Sin movimiento, o sin sitio
// para el teléfono, se ve la hoja ya rellena y la billetera como estaba.
const step = ref(3)
const timers: ReturnType<typeof setTimeout>[] = []
onMounted(() => {
  if (prefersReducedMotion() || !window.matchMedia?.('(min-width: 701px)').matches) return
  step.value = 0
  ;[1700, 2100, 2900, 3900].forEach((wait, index) =>
    timers.push(setTimeout(() => (step.value = index + 1), wait)),
  )
})
onBeforeUnmount(() => timers.forEach(clearTimeout))
</script>

<template>
  <div class="hero-art">
    <div class="hero-phone">
      <p class="scribble hero-scribble" aria-hidden="true">
        así se anota un café
        <svg viewBox="0 0 40 46" width="34" height="39" focusable="false">
          <path d="M4 12C22 8 32 20 29 41" />
          <path d="M20 32L29 42L38 33" />
        </svg>
      </p>
      <PhoneMock :step="step" />
    </div>
    <WalletMock :spent="step === 4" />
  </div>
</template>
