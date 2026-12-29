<script lang="ts">
export interface FilterOption {
  value: string
  label: string
  /** Bajo qué título va («Gastos», «Archivadas»). */
  group?: string
}
</script>

<script setup lang="ts">
import { computed, ref } from 'vue'
import { Check, ChevronDown, X } from '@lucide/vue'
import {
  DropdownMenuContent,
  DropdownMenuFilter,
  DropdownMenuItemIndicator,
  DropdownMenuLabel,
  DropdownMenuPortal,
  DropdownMenuRadioGroup,
  DropdownMenuRadioItem,
  DropdownMenuRoot,
  DropdownMenuTrigger,
} from 'reka-ui'
import { foldText } from '../../lib/search'

// Un filtro de la lista: dice qué filtra («Cuenta») o lo que tiene puesto («Efectivo»), y entonces se
// quita con su «×» sin abrir el menú. Con muchas opciones, el menú lleva un buscador.
const props = defineProps<{
  name: string
  /** Lo que tiene puesto, en palabras; vacío si nada. */
  current: string
  options: FilterOption[]
}>()
const model = defineModel<string>({ required: true })
defineSlots<{ option(props: { option: FilterOption }): unknown }>()

const query = ref('')
const searchable = computed(() => props.options.length > 9)
const groups = computed(() => {
  const needle = foldText(query.value.trim())
  const map = new Map<string, FilterOption[]>()
  for (const option of props.options) {
    if (needle && !foldText(option.label).includes(needle)) continue
    const list = map.get(option.group ?? '') ?? []
    list.push(option)
    map.set(option.group ?? '', list)
  }
  return [...map]
})
const touch = typeof window !== 'undefined' && !!window.matchMedia?.('(pointer: coarse)').matches
</script>

<template>
  <div class="filter-chip" :class="{ 'is-set': current }">
    <DropdownMenuRoot @update:open="query = ''">
      <DropdownMenuTrigger class="filter-open" :aria-label="current ? `${name}: ${current}` : name">
        <span>{{ current || name }}</span>
        <ChevronDown v-if="!current" :size="16" aria-hidden="true" />
      </DropdownMenuTrigger>
      <DropdownMenuPortal>
        <DropdownMenuContent
          class="menu filter-menu"
          align="start"
          :side-offset="8"
          :collision-padding="12"
          :aria-label="name"
        >
          <DropdownMenuFilter
            v-if="searchable"
            v-model="query"
            class="menu-filter"
            :placeholder="`Buscar ${name.toLowerCase()}`"
            :aria-label="`Buscar ${name.toLowerCase()}`"
            :auto-focus="!touch"
          />
          <DropdownMenuRadioGroup v-model="model">
            <template v-for="[group, items] in groups" :key="group">
              <DropdownMenuLabel v-if="group" class="menu-heading">{{ group }}</DropdownMenuLabel>
              <DropdownMenuRadioItem
                v-for="option in items"
                :key="option.value"
                class="menu-item"
                :value="option.value"
              >
                <slot name="option" :option="option" />
                <span class="menu-text">{{ option.label }}</span>
                <DropdownMenuItemIndicator class="menu-check">
                  <Check :size="16" aria-hidden="true" />
                </DropdownMenuItemIndicator>
              </DropdownMenuRadioItem>
            </template>
          </DropdownMenuRadioGroup>
          <p v-if="!groups.length" class="menu-heading" role="status">Nada con «{{ query }}».</p>
        </DropdownMenuContent>
      </DropdownMenuPortal>
    </DropdownMenuRoot>
    <button
      v-if="current"
      type="button"
      class="filter-clear"
      :aria-label="`Quitar ${name.toLowerCase()}: ${current}`"
      @click="model = ''"
    >
      <X :size="15" aria-hidden="true" />
    </button>
  </div>
</template>
