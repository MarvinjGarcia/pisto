<script setup lang="ts">
// Al pie de lo que se revisa de una vez: aplicarlo, por dónde va y qué falló.
defineProps<{
  label: string
  applying: boolean
  progress: { done: number; total: number }
  error: string
  disabled?: boolean
}>()
defineEmits<{ apply: []; cancel: [] }>()
</script>

<template>
  <div class="sheet-foot">
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>
    <div v-if="applying" class="apply-progress" role="status">
      <progress :value="progress.done" :max="progress.total" />
      Guardando {{ progress.done }} de {{ progress.total }}…
    </div>
    <div class="foot-actions">
      <button type="button" class="btn btn-ghost" :disabled="applying" @click="$emit('cancel')">
        Ahora no
      </button>
      <button
        type="button"
        class="btn btn-primary"
        :disabled="applying || disabled"
        :aria-busy="applying"
        @click="$emit('apply')"
      >
        {{ label }}
      </button>
    </div>
  </div>
</template>
