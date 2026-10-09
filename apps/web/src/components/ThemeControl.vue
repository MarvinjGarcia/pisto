<script setup lang="ts">
import { Moon, Sun } from '@lucide/vue'
import { useThemeStore } from '../stores/theme'
const theme = useThemeStore()
theme.initialize()
</script>
<template>
  <label class="theme-control">
    <component :is="theme.dark ? Moon : Sun" :size="18" aria-hidden="true" />
    <select v-model="theme.preference" aria-label="Tema de la aplicación">
      <option value="system">Sistema</option>
      <option value="light">Claro</option>
      <option value="dark">Oscuro</option>
    </select>
  </label>
</template>
