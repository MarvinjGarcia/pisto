<script setup lang="ts">
import { Eye, EyeOff } from '@lucide/vue'
import { useHideBalances } from '../../composables/useHideBalances'

// El ojo de «Ocultar saldos»: la misma preferencia en todas las pantallas que muestran totales.
defineProps<{ small?: boolean }>()
const { hidden, toggle } = useHideBalances()
</script>

<template>
  <button
    type="button"
    class="icon-button"
    :class="{ small }"
    :aria-label="hidden ? 'Mostrar saldos' : 'Ocultar saldos'"
    :aria-pressed="hidden"
    @click="toggle"
  >
    <component :is="hidden ? EyeOff : Eye" :size="small ? 18 : 20" aria-hidden="true" />
  </button>
</template>
