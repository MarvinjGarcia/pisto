<script setup lang="ts">
import { computed, ref } from 'vue'
import { Eye, EyeOff } from '@lucide/vue'

const props = defineProps<{
  id: string
  label: string
  autocomplete: 'new-password' | 'current-password'
  disabled?: boolean
  minlength?: number
  /** Mensaje de validación; se enlaza al campo para que el lector de pantalla lo lea. */
  error?: string
  hint?: string
}>()
const model = defineModel<string>({ required: true })
const visible = ref(false)
const describedBy = computed(() =>
  props.error ? `${props.id}-error` : props.hint ? `${props.id}-hint` : undefined,
)
</script>

<template>
  <div class="field">
    <label :for="id"
      ><span>{{ label }}</span></label
    >
    <div class="password-control">
      <input
        :id="id"
        v-model="model"
        :type="visible ? 'text' : 'password'"
        :autocomplete="autocomplete"
        :minlength="minlength"
        :aria-invalid="error ? 'true' : undefined"
        :aria-describedby="describedBy"
        autocapitalize="off"
        spellcheck="false"
        required
        :disabled="disabled"
      />
      <button
        type="button"
        class="password-toggle"
        :disabled="disabled"
        :aria-controls="id"
        :aria-pressed="visible"
        :aria-label="`${visible ? 'Ocultar' : 'Mostrar'} ${label.toLowerCase()}`"
        @click="visible = !visible"
      >
        <EyeOff v-if="visible" :size="20" aria-hidden="true" />
        <Eye v-else :size="20" aria-hidden="true" />
      </button>
    </div>
    <small v-if="hint && !error" :id="`${id}-hint`" class="field-hint">{{ hint }}</small>
    <small v-if="error" :id="`${id}-error`" class="field-error">{{ error }}</small>
  </div>
</template>
