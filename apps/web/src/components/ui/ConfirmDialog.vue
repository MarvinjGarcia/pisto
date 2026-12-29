<script setup lang="ts">
import {
  AlertDialogAction,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogOverlay,
  AlertDialogPortal,
  AlertDialogRoot,
  AlertDialogTitle,
} from 'reka-ui'
import { useConfirmStore } from '../../stores/confirm'

const confirm = useConfirmStore()
function onOpenChange(open: boolean) {
  if (!open) queueMicrotask(() => confirm.answer(false))
}
// Pulsar «Aceptar» también cierra el diálogo; la respuesta «no» se da un instante después para
// que no se adelante a la respuesta «sí» (la segunda llamada no tiene efecto).
</script>

<template>
  <AlertDialogRoot :open="confirm.state !== null" @update:open="onOpenChange">
    <AlertDialogPortal>
      <AlertDialogOverlay class="overlay is-question" />
      <AlertDialogContent v-if="confirm.state" class="dialog">
        <AlertDialogTitle class="dialog-title">{{ confirm.state.title }}</AlertDialogTitle>
        <AlertDialogDescription class="dialog-text">{{
          confirm.state.message
        }}</AlertDialogDescription>
        <div class="dialog-actions">
          <AlertDialogCancel class="btn btn-ghost" @click="confirm.answer(false)">
            {{ confirm.state.cancelLabel }}
          </AlertDialogCancel>
          <AlertDialogAction
            class="btn"
            :class="confirm.state.tone === 'danger' ? 'btn-danger' : 'btn-primary'"
            @click="confirm.answer(true)"
          >
            {{ confirm.state.confirmLabel }}
          </AlertDialogAction>
        </div>
      </AlertDialogContent>
    </AlertDialogPortal>
  </AlertDialogRoot>
</template>
