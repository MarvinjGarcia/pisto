<script setup lang="ts">
import { X } from '@lucide/vue'
import {
  DialogClose,
  DialogContent,
  DialogDescription,
  DialogOverlay,
  DialogPortal,
  DialogRoot,
  DialogTitle,
} from 'reka-ui'

// Panel lateral en escritorio y hoja inferior en móvil, para formularios cortos (cuenta, categoría).
// Reka UI se ocupa del foco, de Esc y de devolver el foco a quien lo abrió.
defineProps<{
  open: boolean
  title: string
  description: string
  /** Sale encima de otra hoja abierta, y la atenúa. */
  stacked?: boolean
}>()
defineEmits<{
  'update:open': [value: boolean]
  /** Al abrirse: `preventDefault()` para llevar el foco a otro sitio. */
  autoFocus: [event: Event]
}>()
</script>

<template>
  <DialogRoot :open="open" @update:open="(value) => $emit('update:open', value)">
    <DialogPortal>
      <DialogOverlay class="overlay" :class="{ 'is-stacked': stacked }" />
      <DialogContent
        class="sheet sheet-side"
        :class="{ 'is-stacked': stacked }"
        @open-auto-focus="(event) => $emit('autoFocus', event)"
      >
        <div class="sheet-head">
          <DialogTitle class="sheet-title">{{ title }}</DialogTitle>
          <DialogClose class="icon-button" aria-label="Cerrar">
            <X :size="20" aria-hidden="true" />
          </DialogClose>
        </div>
        <DialogDescription class="visually-hidden">{{ description }}</DialogDescription>
        <slot />
      </DialogContent>
    </DialogPortal>
  </DialogRoot>
</template>
