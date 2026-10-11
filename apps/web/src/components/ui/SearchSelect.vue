<script setup lang="ts">
import { computed, nextTick, ref, useId, watch } from 'vue'
import { Check, ChevronsUpDown } from '@lucide/vue'
import { filterOptions, type PickerOption } from '../../lib/pickerOptions'

// Selector con búsqueda (patrón «combobox» de ARIA): se escribe para acotar una lista larga y se
// elige con el ratón o con las flechas y Enter. Sin ventana flotante: la lista se abre bajo el campo.
const props = defineProps<{
  label: string
  options: PickerOption[]
  placeholder?: string
  hint?: string
  disabled?: boolean
}>()
const model = defineModel<string>({ required: true })

const maxShown = 120
const id = useId()
const listId = `${id}-list`
const open = ref(false)
const text = ref('')
const filtering = ref(false)
const active = ref(0)

const selected = computed(() => props.options.find((o) => o.value === model.value))
const results = computed(() =>
  filtering.value ? filterOptions(props.options, text.value) : props.options,
)
// Sin escribir se ofrece la lista completa (para ver la opción actual); al escribir, las primeras.
const shown = computed(() => (filtering.value ? results.value.slice(0, maxShown) : results.value))
const optionId = (index: number) => `${id}-option-${index}`

function reset() {
  text.value = selected.value?.display ?? model.value
  filtering.value = false
}
watch(() => [model.value, props.options], reset, { immediate: true })

function show() {
  if (props.disabled) return
  open.value = true
  const index = shown.value.findIndex((o) => o.value === model.value)
  active.value = Math.max(0, index)
  void nextTick(scroll)
}
function close() {
  open.value = false
  reset()
}
function choose(option: PickerOption) {
  model.value = option.value
  open.value = false
  text.value = option.display
  filtering.value = false
}
function scroll() {
  document.getElementById(optionId(active.value))?.scrollIntoView?.({ block: 'nearest' })
}
function onInput() {
  filtering.value = true
  open.value = true
  active.value = 0
}
function onKey(event: KeyboardEvent) {
  const count = shown.value.length
  if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
    event.preventDefault()
    if (!open.value) return show()
    if (!count) return
    active.value = (active.value + (event.key === 'ArrowDown' ? 1 : -1) + count) % count
    void nextTick(scroll)
  } else if (event.key === 'Home' || event.key === 'End') {
    if (!open.value || !count) return
    event.preventDefault()
    active.value = event.key === 'Home' ? 0 : count - 1
    void nextTick(scroll)
  } else if (event.key === 'Enter') {
    if (!open.value) return
    event.preventDefault()
    const option = shown.value[active.value]
    if (option) choose(option)
  } else if (event.key === 'Escape' && open.value) {
    event.preventDefault()
    event.stopPropagation()
    close()
  }
}
</script>

<template>
  <div class="field combo">
    <label :for="`${id}-input`">
      <span>{{ label }}</span>
    </label>
    <div class="combo-box">
      <input
        :id="`${id}-input`"
        v-model="text"
        role="combobox"
        type="text"
        autocomplete="off"
        autocapitalize="off"
        spellcheck="false"
        :placeholder="placeholder"
        :disabled="disabled"
        :aria-expanded="open"
        :aria-controls="listId"
        aria-autocomplete="list"
        :aria-activedescendant="open && shown.length ? optionId(active) : undefined"
        @focus="(event) => (event.target as HTMLInputElement).select()"
        @click="show"
        @input="onInput"
        @keydown="onKey"
        @blur="close"
      />
      <ChevronsUpDown class="combo-icon" :size="18" aria-hidden="true" />
      <ul v-show="open" :id="listId" class="combo-list" role="listbox" :aria-label="label">
        <li
          v-for="(option, index) in shown"
          :id="optionId(index)"
          :key="option.value"
          role="option"
          class="combo-option"
          :class="{ 'is-active': index === active }"
          :aria-selected="option.value === model"
          @mousedown.prevent
          @click="choose(option)"
          @mousemove="active = index"
        >
          <span class="combo-text">
            <span>{{ option.label }}</span>
            <small v-if="option.detail" class="muted">{{ option.detail }}</small>
          </span>
          <Check v-if="option.value === model" :size="16" aria-hidden="true" />
        </li>
        <li v-if="!shown.length" class="combo-empty muted" role="presentation">
          No hay resultados para «{{ text.trim() }}».
        </li>
        <li v-else-if="results.length > shown.length" class="combo-empty muted" role="presentation">
          Mostrando {{ shown.length }} de {{ results.length }}. Escribe para acotar.
        </li>
      </ul>
    </div>
    <small v-if="hint" class="field-hint">{{ hint }}</small>
  </div>
</template>
