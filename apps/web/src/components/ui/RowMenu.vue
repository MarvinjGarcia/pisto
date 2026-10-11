<script setup lang="ts">
import type { Component } from 'vue'
import { Ellipsis } from '@lucide/vue'
import {
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuPortal,
  DropdownMenuRoot,
  DropdownMenuTrigger,
} from 'reka-ui'

// El menú «⋯» de una fila (editar, archivar…): un solo botón de 44 px en lugar de varios botones
// de texto repetidos en cada fila. Reka UI da las flechas, Esc y el foco de vuelta.
export interface RowMenuItem {
  id: string
  label: string
  icon: Component
}
defineProps<{ label: string; items: RowMenuItem[]; disabled?: boolean }>()
const emit = defineEmits<{ select: [id: string] }>()
</script>

<template>
  <DropdownMenuRoot>
    <DropdownMenuTrigger class="icon-button" :aria-label="label" :disabled="disabled">
      <Ellipsis :size="20" aria-hidden="true" />
    </DropdownMenuTrigger>
    <DropdownMenuPortal>
      <DropdownMenuContent class="menu" align="end" :side-offset="6">
        <DropdownMenuItem
          v-for="item in items"
          :key="item.id"
          class="menu-item"
          @select="emit('select', item.id)"
        >
          <span class="menu-icon"><component :is="item.icon" :size="16" aria-hidden="true" /></span>
          {{ item.label }}
        </DropdownMenuItem>
      </DropdownMenuContent>
    </DropdownMenuPortal>
  </DropdownMenuRoot>
</template>
