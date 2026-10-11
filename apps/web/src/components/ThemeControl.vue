<script setup lang="ts">
import { computed } from 'vue'
import { Moon, Sun } from '@lucide/vue'
import { useThemeStore } from '../stores/theme'

// Un botón de icono para la cabecera pública: muestra a qué tema se pasa al pulsarlo (luna en claro,
// sol en oscuro). Elige un tema explícito; «Sistema» sigue disponible en el menú de cuenta.
const theme = useThemeStore()
theme.initialize()
const label = computed(() => (theme.dark ? 'Cambiar al tema claro' : 'Cambiar al tema oscuro'))
function toggle() {
  theme.preference = theme.dark ? 'light' : 'dark'
}
</script>

<template>
  <button
    type="button"
    class="icon-button theme-toggle"
    :aria-label="label"
    :title="label"
    @click="toggle"
  >
    <Sun v-if="theme.dark" :key="'sun'" :size="20" aria-hidden="true" />
    <Moon v-else :key="'moon'" :size="20" aria-hidden="true" />
  </button>
</template>
