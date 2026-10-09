<script setup lang="ts">
import { ref } from 'vue'
import { Eye, EyeOff } from '@lucide/vue'

defineProps<{
  id: string
  label: string
  autocomplete: 'new-password' | 'current-password'
  disabled?: boolean
  minlength?: number
}>()
const model = defineModel<string>({ required: true })
const visible = ref(false)
</script>

<template>
  <div class="password-field">
    <label :for="id">{{ label }}</label>
    <div class="password-control">
      <input
        :id="id"
        v-model="model"
        :type="visible ? 'text' : 'password'"
        :autocomplete="autocomplete"
        :minlength="minlength"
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
  </div>
</template>
