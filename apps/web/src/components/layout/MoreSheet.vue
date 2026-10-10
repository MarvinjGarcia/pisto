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
import { importLink, manageLinks, settingsLink } from '../../layouts/navigation'

defineProps<{ open: boolean }>()
const emit = defineEmits<{ 'update:open': [value: boolean] }>()
const links = [...manageLinks, importLink, settingsLink]
</script>

<template>
  <DialogRoot :open="open" @update:open="(value) => emit('update:open', value)">
    <DialogPortal>
      <DialogOverlay class="overlay" />
      <DialogContent class="sheet sheet-bottom">
        <div class="sheet-head">
          <DialogTitle class="sheet-title">Más</DialogTitle>
          <DialogClose class="icon-button" aria-label="Cerrar"
            ><X :size="20" aria-hidden="true"
          /></DialogClose>
        </div>
        <DialogDescription class="visually-hidden">
          Cuentas, categorías, importar un respaldo y configuración.
        </DialogDescription>
        <nav class="more-list" aria-label="Más opciones">
          <RouterLink
            v-for="link in links"
            :key="link.to"
            :to="link.to"
            class="more-item"
            @click="emit('update:open', false)"
          >
            <component :is="link.icon" :size="20" aria-hidden="true" />
            {{ link.label }}
          </RouterLink>
        </nav>
      </DialogContent>
    </DialogPortal>
  </DialogRoot>
</template>
