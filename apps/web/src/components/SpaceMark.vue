<script setup lang="ts">
import { Layers } from '@lucide/vue'
import { categoryIcon } from '../lib/categoryIcons'
import type { SpaceStyle } from '../lib/spaceStyle'

// El cuadro de color de un espacio, con su icono.
withDefaults(defineProps<{ look: SpaceStyle; size?: number }>(), { size: 40 })
</script>

<template>
  <span
    class="space-mark"
    :style="{ width: `${size}px`, background: look.color }"
    aria-hidden="true"
  >
    <component
      :is="look.icon ? categoryIcon(look.icon).component : Layers"
      :size="Math.round(size * 0.52)"
    />
  </span>
</template>
