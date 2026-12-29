<script setup lang="ts">
import { Pencil, X } from '@lucide/vue'

defineProps<{ id: string; disabled?: boolean }>()
const model = defineModel<string>({ required: true })
</script>

<template>
  <div class="form-pill note-pill" :class="{ 'is-filled': model }">
    <Pencil :size="15" aria-hidden="true" />
    <label class="visually-hidden" :for="id">Nota</label>
    <input
      :id="id"
      v-model="model"
      type="text"
      maxlength="1000"
      placeholder="Nota"
      autocomplete="off"
      :disabled="disabled"
    />
    <button
      v-if="model && !disabled"
      type="button"
      class="note-clear"
      aria-label="Quitar nota"
      @click="model = ''"
    >
      <X :size="15" aria-hidden="true" />
    </button>
  </div>
</template>
