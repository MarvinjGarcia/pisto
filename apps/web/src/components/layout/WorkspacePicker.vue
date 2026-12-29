<script setup lang="ts">
import { computed } from 'vue'
import { Check, ChevronDown, Plus, Settings2 } from '@lucide/vue'
import {
  DropdownMenuRoot,
  DropdownMenuTrigger,
  DropdownMenuPortal,
  DropdownMenuContent,
  DropdownMenuLabel,
  DropdownMenuItem,
  DropdownMenuSeparator,
} from 'reka-ui'
import { useSpaceStyles } from '../../lib/spaceStyle'
import SpaceMark from '../SpaceMark.vue'

const props = defineProps<{
  spaces: { id: string; name: string; base_currency: string }[]
  selected: string
  disabled: boolean
}>()
defineEmits<{ select: [id: string] }>()
const styles = useSpaceStyles()
const active = computed(() => props.spaces.find((s) => s.id === props.selected))
</script>

<template>
  <DropdownMenuRoot>
    <DropdownMenuTrigger class="workspace-trigger" aria-label="Espacio activo" :disabled="disabled">
      <SpaceMark v-if="active" :look="styles.look(active, spaces)" :size="32" />
      <span class="workspace-trigger-copy"
        ><span class="workspace-caption">Espacio activo</span
        ><strong>{{ active?.name ?? 'Sin espacios' }}</strong></span
      >
      <span v-if="active" class="workspace-currency">{{ active.base_currency }}</span>
      <ChevronDown :size="16" aria-hidden="true" />
    </DropdownMenuTrigger>
    <DropdownMenuPortal>
      <DropdownMenuContent
        class="menu workspace-menu"
        align="start"
        :side-offset="8"
        :collision-padding="12"
      >
        <DropdownMenuLabel class="menu-heading">Tus espacios</DropdownMenuLabel>
        <div class="workspace-options">
          <DropdownMenuItem
            v-for="space in spaces"
            :key="space.id"
            class="menu-item workspace-option"
            :class="{ 'is-current': space.id === selected }"
            :disabled="disabled"
            @select="$emit('select', space.id)"
          >
            <SpaceMark :look="styles.look(space, spaces)" :size="36" />
            <span class="workspace-option-copy"
              ><strong>{{ space.name }}</strong
              ><span
                >{{ space.base_currency }} ·
                {{ space.id === selected ? 'En uso' : 'Cambiar a este espacio' }}</span
              ></span
            >
            <Check v-if="space.id === selected" :size="18" aria-label="Seleccionado" />
          </DropdownMenuItem>
        </div>
        <DropdownMenuSeparator class="menu-separator" />
        <DropdownMenuItem class="menu-item" :disabled="disabled" @select="$emit('select', 'create')"
          ><Plus :size="18" aria-hidden="true" />Nuevo espacio</DropdownMenuItem
        >
        <DropdownMenuItem class="menu-item" :disabled="disabled" @select="$emit('select', 'manage')"
          ><Settings2 :size="18" aria-hidden="true" />Gestionar espacios</DropdownMenuItem
        >
      </DropdownMenuContent>
    </DropdownMenuPortal>
  </DropdownMenuRoot>
</template>

<style scoped>
.workspace-trigger {
  display: flex;
  align-items: center;
  gap: 0.65rem;
  min-height: 48px;
  max-width: min(24rem, 100%);
  padding: 0.4rem 0.9rem 0.4rem 0.5rem;
  border: 0;
  border-radius: var(--radius-pill);
  background: var(--color-surface);
  color: var(--color-text);
  font: inherit;
  cursor: pointer;
}
.workspace-trigger:hover,
.workspace-trigger[data-state='open'] {
  background: var(--color-surface-muted);
}
.workspace-trigger:disabled {
  opacity: 0.5;
  cursor: wait;
}
.workspace-trigger-copy {
  display: grid;
  text-align: left;
  gap: 0.1rem;
  min-width: 0;
}
.workspace-trigger-copy strong {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
  font-size: 0.875rem;
}
.workspace-caption {
  color: var(--color-muted);
  font-size: 0.65rem;
}
.workspace-currency {
  color: var(--color-muted);
  font-size: 0.75rem;
  margin-left: 0.4rem;
}
.workspace-menu {
  width: min(330px, calc(100vw - 24px));
  max-width: calc(100vw - 24px);
}
.workspace-options {
  max-height: min(340px, 50vh);
  overflow-y: auto;
}
.workspace-option {
  min-height: 64px;
  gap: 0.7rem;
  margin: 0.25rem 0;
}
.workspace-option.is-current {
  background: var(--color-active);
}
.workspace-option-copy {
  display: grid;
  gap: 0.2rem;
  flex: 1;
  min-width: 0;
}
.workspace-option-copy strong {
  overflow-wrap: anywhere;
  font-size: 0.875rem;
}
.workspace-option-copy > span {
  color: var(--color-muted);
  font-size: 0.75rem;
}
@media (max-width: 599px) {
  .workspace-currency,
  .workspace-caption {
    display: none;
  }
  .workspace-trigger {
    gap: 0.5rem;
    min-height: 44px;
  }
}
@media (max-width: 379px) {
  .workspace-trigger .space-mark {
    display: none;
  }
  .workspace-trigger {
    padding-inline: 0.8rem 0.6rem;
  }
  .workspace-trigger-copy strong {
    font-size: 0.8rem;
  }
}
</style>
