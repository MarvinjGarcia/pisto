<script setup lang="ts">
import { computed } from 'vue'
import { Check, LogOut, Monitor, Moon, Settings, Sun } from '@lucide/vue'
import {
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuItemIndicator,
  DropdownMenuLabel,
  DropdownMenuPortal,
  DropdownMenuRadioGroup,
  DropdownMenuRadioItem,
  DropdownMenuRoot,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from 'reka-ui'
import { useRouter } from 'vue-router'
import { useThemeStore } from '../../stores/theme'

const props = defineProps<{
  name: string
  email: string
  workspaces: { id: string; name: string; base_currency: string }[]
  selected: string
  signingOut?: boolean
}>()
const emit = defineEmits<{ select: [id: string]; signOut: [] }>()
const router = useRouter()
const theme = useThemeStore()
theme.initialize()
const initial = computed(() => (props.name || props.email || '?').trim().charAt(0).toUpperCase())
const themes = [
  { value: 'system', label: 'Sistema', icon: Monitor },
  { value: 'light', label: 'Claro', icon: Sun },
  { value: 'dark', label: 'Oscuro', icon: Moon },
] as const
</script>

<template>
  <DropdownMenuRoot>
    <DropdownMenuTrigger class="avatar-button" aria-label="Mi cuenta">
      <span aria-hidden="true">{{ initial }}</span>
    </DropdownMenuTrigger>
    <DropdownMenuPortal>
      <DropdownMenuContent class="menu" align="end" :side-offset="8">
        <DropdownMenuLabel class="menu-identity">
          <strong v-if="name">{{ name }}</strong>
          <span>{{ email }}</span>
        </DropdownMenuLabel>

        <template v-if="workspaces.length > 1">
          <DropdownMenuSeparator class="menu-separator" />
          <DropdownMenuLabel class="menu-heading">Espacio</DropdownMenuLabel>
          <DropdownMenuRadioGroup
            :model-value="selected"
            @update:model-value="(value) => emit('select', String(value))"
          >
            <DropdownMenuRadioItem
              v-for="space in workspaces"
              :key="space.id"
              :value="space.id"
              class="menu-item"
            >
              <span class="menu-icon">
                <DropdownMenuItemIndicator
                  ><Check :size="16" aria-hidden="true"
                /></DropdownMenuItemIndicator>
              </span>
              {{ space.name }} · {{ space.base_currency }}
            </DropdownMenuRadioItem>
          </DropdownMenuRadioGroup>
        </template>

        <DropdownMenuSeparator class="menu-separator" />
        <DropdownMenuLabel class="menu-heading">Tema</DropdownMenuLabel>
        <DropdownMenuRadioGroup v-model="theme.preference">
          <DropdownMenuRadioItem
            v-for="option in themes"
            :key="option.value"
            :value="option.value"
            class="menu-item"
          >
            <span class="menu-icon">
              <DropdownMenuItemIndicator
                ><Check :size="16" aria-hidden="true"
              /></DropdownMenuItemIndicator>
            </span>
            <component :is="option.icon" :size="16" aria-hidden="true" />
            {{ option.label }}
          </DropdownMenuRadioItem>
        </DropdownMenuRadioGroup>

        <DropdownMenuSeparator class="menu-separator" />
        <DropdownMenuItem class="menu-item" @select="router.push('/dashboard/settings')">
          <span class="menu-icon"><Settings :size="16" aria-hidden="true" /></span>
          Configuración
        </DropdownMenuItem>
        <DropdownMenuItem class="menu-item" :disabled="signingOut" @select="emit('signOut')">
          <span class="menu-icon"><LogOut :size="16" aria-hidden="true" /></span>
          Cerrar sesión
        </DropdownMenuItem>
      </DropdownMenuContent>
    </DropdownMenuPortal>
  </DropdownMenuRoot>
</template>
