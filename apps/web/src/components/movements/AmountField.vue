<script setup lang="ts">
import { computed, ref } from 'vue'
import { readAmount } from '../../lib/amountInput'
import { currencySymbol, formatTypedAmount } from '../../lib/money'

// El importe en grande: agrupa los miles mientras se escribe y se encoge hasta caber entero.
const props = defineProps<{
  id: string
  currency: string
  income?: boolean
  disabled?: boolean
  /** Por qué se pregunta; sin él, «Importe en HNL». */
  label?: string
  placeholder?: string
  /** Cuántos dígitos enteros admite. */
  units?: number
  invalid?: boolean
}>()
/** Sin comas («1250.5»); en el campo se ve agrupado. */
const model = defineModel<string>({ required: true })
const input = ref<HTMLInputElement | null>(null)
const text = computed(() => (model.value ? formatTypedAmount(model.value) : ''))

function onInput(event: Event) {
  const field = event.target as HTMLInputElement
  const { data, inputType } = event as InputEvent
  // Lo pegado llega sin `data`: cuenta como un texto entero.
  const inserted = data ?? (inputType?.startsWith('delete') ? null : field.value)
  const caret = field.selectionStart ?? field.value.length
  const next = readAmount(field.value, caret, inserted, props.units)
  model.value = next.typed
  field.value = next.text
  field.setSelectionRange?.(next.caret, next.caret)
}
function focus() {
  input.value?.focus()
  const end = input.value?.value.length ?? 0
  input.value?.setSelectionRange?.(end, end)
}
defineExpose({ focus })
</script>

<template>
  <div class="amount-row">
    <span class="amount-symbol" aria-hidden="true">{{ currencySymbol(currency) }}</span>
    <label class="visually-hidden" :for="id">{{ label ?? `Importe en ${currency}` }}</label>
    <input
      :id="id"
      ref="input"
      class="amount-input tabular"
      :class="{ 'is-income': income && !!model }"
      type="text"
      inputmode="decimal"
      autocomplete="off"
      :placeholder="placeholder ?? '0'"
      :value="text"
      :style="{ '--digits': Math.max(1, text.length) }"
      :disabled="disabled"
      :aria-invalid="invalid || undefined"
      @input="onInput"
    />
  </div>
</template>
