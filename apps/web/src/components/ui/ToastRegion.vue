<script setup lang="ts">
import { X } from '@lucide/vue'
import { useToastStore } from '../../stores/toasts'

const toasts = useToastStore()
function act(toast: { id: number; onAction?: () => void }) {
  toast.onAction?.()
  toasts.dismiss(toast.id)
}
</script>

<template>
  <div class="toast-region" aria-live="polite" aria-atomic="false">
    <TransitionGroup name="toast">
      <div
        v-for="toast in toasts.toasts"
        :key="toast.id"
        class="toast"
        :class="{ 'is-error': toast.tone === 'error' }"
        :role="toast.tone === 'error' ? 'alert' : 'status'"
      >
        <span class="toast-text">{{ toast.message }}</span>
        <button v-if="toast.actionLabel" type="button" class="toast-action" @click="act(toast)">
          {{ toast.actionLabel }}
        </button>
        <button
          type="button"
          class="toast-close"
          aria-label="Cerrar aviso"
          @click="toasts.dismiss(toast.id)"
        >
          <X :size="16" aria-hidden="true" />
        </button>
      </div>
    </TransitionGroup>
  </div>
</template>
