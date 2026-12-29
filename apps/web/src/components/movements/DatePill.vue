<script setup lang="ts">
import { computed, nextTick, ref } from 'vue'
import { CalendarDays, Check, ChevronDown } from '@lucide/vue'
import {
  DropdownMenuContent,
  DropdownMenuItemIndicator,
  DropdownMenuPortal,
  DropdownMenuRadioGroup,
  DropdownMenuRadioItem,
  DropdownMenuRoot,
  DropdownMenuTrigger,
} from 'reka-ui'
import { formatDay, parseApiDay } from '../../lib/format'
import type { When } from '../../lib/movementForm'

// El día: hoy casi siempre, ayer a veces y, si no, el calendario del navegador.
const props = defineProps<{ disabled?: boolean }>()
const when = defineModel<When>('when', { required: true })
/** `YYYY-MM-DD`, cuando es otra fecha. */
const picked = defineModel<string>('picked', { required: true })

const options = [
  ['today', 'Hoy'],
  ['yesterday', 'Ayer'],
  ['other', 'Otra fecha…'],
] as const
const label = computed(() =>
  when.value === 'today'
    ? 'Hoy'
    : when.value === 'yesterday'
      ? 'Ayer'
      : picked.value
        ? formatDay(parseApiDay(picked.value))
        : 'Elige la fecha',
)
const input = ref<HTMLInputElement | null>(null)
async function choose(value: unknown) {
  when.value = value as When
  if (value !== 'other') return
  await nextTick()
  // El menú devuelve el foco a su botón al cerrarse: el calendario se abre después.
  setTimeout(() => {
    input.value?.focus()
    try {
      input.value?.showPicker?.()
    } catch {
      /* Sin permiso para abrirlo solo, el campo queda enfocado. */
    }
  }, 60)
}
</script>

<template>
  <div class="date-pill">
    <DropdownMenuRoot>
      <DropdownMenuTrigger
        class="form-pill"
        :disabled="props.disabled"
        :aria-label="`Fecha: ${label}. Cambiar`"
      >
        <CalendarDays :size="16" aria-hidden="true" />
        <!-- Con otra fecha, la dice el campo de al lado. -->
        <span v-if="when !== 'other'">{{ label }}</span>
        <ChevronDown :size="15" aria-hidden="true" />
      </DropdownMenuTrigger>
      <DropdownMenuPortal>
        <DropdownMenuContent class="menu filter-menu" align="start" :side-offset="6">
          <DropdownMenuRadioGroup :model-value="when" @update:model-value="choose">
            <DropdownMenuRadioItem
              v-for="[value, text] in options"
              :key="value"
              class="menu-item"
              :value="value"
              @select="value === 'other' && when === 'other' && choose('other')"
            >
              <span class="menu-text">{{ text }}</span>
              <DropdownMenuItemIndicator class="menu-check">
                <Check :size="16" aria-hidden="true" />
              </DropdownMenuItemIndicator>
            </DropdownMenuRadioItem>
          </DropdownMenuRadioGroup>
        </DropdownMenuContent>
      </DropdownMenuPortal>
    </DropdownMenuRoot>
    <input
      v-if="when === 'other'"
      ref="input"
      v-model="picked"
      type="date"
      class="date-input"
      aria-label="Fecha del movimiento"
      :disabled="props.disabled"
    />
  </div>
</template>
