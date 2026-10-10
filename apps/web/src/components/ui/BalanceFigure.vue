<script setup lang="ts">
import { computed, toRef } from 'vue'
import { useCountUp } from '../../composables/useCountUp'
import { formatAmount, splitAmount } from '../../lib/money'

// El saldo grande: símbolo y decimales en un tono suave, cifra en negrita. «Cuenta» desde cero al
// aparecer o al cambiar de moneda; el lector de pantalla oye siempre el valor final.
const props = defineProps<{ minor: bigint; currency: string; hidden: boolean }>()
const shown = useCountUp(toRef(props, 'minor'), {
  enabled: computed(() => !props.hidden),
  restart: toRef(props, 'currency'),
})
const parts = computed(() => splitAmount(shown.value, props.currency))
const negative = computed(() => props.minor < 0n && !props.hidden)
const spoken = computed(() =>
  props.hidden ? 'Saldo total oculto' : `Saldo total ${formatAmount(props.minor, props.currency)}`,
)
</script>

<template>
  <p class="balance-figure tabular" :class="{ 'is-negative': negative }" :aria-label="spoken">
    <span aria-hidden="true" class="balance-symbol"
      >{{ negative ? '−' : '' }}{{ parts.symbol }}</span
    >
    <span aria-hidden="true" class="balance-units">{{ hidden ? '••••••' : parts.units }}</span>
    <span v-if="!hidden" aria-hidden="true" class="balance-cents">{{ parts.cents }}</span>
  </p>
</template>
