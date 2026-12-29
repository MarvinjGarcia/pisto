<script setup lang="ts" generic="T extends string">
// Control segmentado accesible: un grupo de botones de radio con aspecto de píldora. El
// seleccionado va en tinta (no en amarillo: el amarillo es solo para actuar).
defineProps<{
  options: readonly { value: T; label: string; detail?: string }[]
  modelValue: T
  label: string
  name: string
  disabled?: boolean
}>()
const emit = defineEmits<{ 'update:modelValue': [value: T] }>()
</script>

<template>
  <fieldset class="segmented" :disabled="disabled">
    <legend class="visually-hidden">{{ label }}</legend>
    <label
      v-for="option in options"
      :key="option.value"
      :class="{ 'is-selected': modelValue === option.value }"
    >
      <input
        type="radio"
        class="visually-hidden"
        :name="name"
        :value="option.value"
        :checked="modelValue === option.value"
        @change="emit('update:modelValue', option.value)"
      />
      {{ option.label }}
      <small v-if="option.detail" class="tabular">{{ option.detail }}</small>
    </label>
  </fieldset>
</template>
