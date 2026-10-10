<script setup lang="ts">
import { computed, nextTick, ref, watch, type Component } from 'vue'
import { CornerDownLeft } from '@lucide/vue'
import {
  DialogContent,
  DialogDescription,
  DialogOverlay,
  DialogPortal,
  DialogRoot,
  DialogTitle,
} from 'reka-ui'
import { fold } from '../../layouts/navigation'

export interface PaletteItem {
  id: string
  label: string
  group: string
  icon?: Component
  keywords?: string
  run: () => void
}

const props = defineProps<{ open: boolean; items: PaletteItem[] }>()
const emit = defineEmits<{ 'update:open': [value: boolean] }>()

const query = ref('')
const active = ref(0)
const input = ref<HTMLInputElement | null>(null)

const results = computed(() => {
  const needle = fold(query.value.trim())
  if (!needle) return props.items
  return props.items.filter((item) => fold(`${item.label} ${item.keywords ?? ''}`).includes(needle))
})
const groups = computed(() => {
  const map = new Map<string, { item: PaletteItem; index: number }[]>()
  results.value.forEach((item, index) => {
    const list = map.get(item.group) ?? []
    list.push({ item, index })
    map.set(item.group, list)
  })
  return [...map.entries()]
})

watch(
  () => props.open,
  async (open) => {
    if (!open) return
    query.value = ''
    active.value = 0
    await nextTick()
    input.value?.focus()
  },
)
watch(query, () => (active.value = 0))

function run(item: PaletteItem) {
  emit('update:open', false)
  item.run()
}
function onKey(event: KeyboardEvent) {
  const count = results.value.length
  if (event.key === 'ArrowDown' && count) {
    event.preventDefault()
    active.value = (active.value + 1) % count
  } else if (event.key === 'ArrowUp' && count) {
    event.preventDefault()
    active.value = (active.value - 1 + count) % count
  } else if (event.key === 'Home') {
    active.value = 0
  } else if (event.key === 'End' && count) {
    active.value = count - 1
  } else if (event.key === 'Enter') {
    event.preventDefault()
    const item = results.value[active.value]
    if (item) run(item)
  }
}
</script>

<template>
  <DialogRoot :open="open" @update:open="(value) => emit('update:open', value)">
    <DialogPortal>
      <DialogOverlay class="overlay" />
      <DialogContent class="palette">
        <DialogTitle class="visually-hidden">Buscar o ir a…</DialogTitle>
        <DialogDescription class="visually-hidden">
          Escribe para filtrar; usa las flechas y Intro para elegir.
        </DialogDescription>
        <input
          ref="input"
          v-model="query"
          class="palette-input"
          type="text"
          role="combobox"
          aria-expanded="true"
          aria-controls="palette-list"
          :aria-activedescendant="results.length ? `palette-${active}` : undefined"
          aria-label="Buscar o ir a…"
          placeholder="Buscar o ir a…"
          autocomplete="off"
          spellcheck="false"
          @keydown="onKey"
        />
        <div id="palette-list" class="palette-list" role="listbox" aria-label="Resultados">
          <template v-for="[group, entries] in groups" :key="group">
            <p class="palette-group" role="presentation">{{ group }}</p>
            <div
              v-for="{ item, index } in entries"
              :id="`palette-${index}`"
              :key="item.id"
              class="palette-item"
              :class="{ 'is-active': index === active }"
              role="option"
              :aria-selected="index === active"
              @mousemove="active = index"
              @click="run(item)"
            >
              <component :is="item.icon" v-if="item.icon" :size="18" aria-hidden="true" />
              <span>{{ item.label }}</span>
              <CornerDownLeft
                v-if="index === active"
                :size="14"
                aria-hidden="true"
                class="palette-enter"
              />
            </div>
          </template>
          <p v-if="!results.length" class="palette-empty" role="status">
            No encontramos nada con «{{ query }}».
          </p>
        </div>
      </DialogContent>
    </DialogPortal>
  </DialogRoot>
</template>
