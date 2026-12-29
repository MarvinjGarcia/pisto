<script setup lang="ts">
import { computed } from 'vue'
import { Check, LogOut, Monitor, Moon, Palette, Settings, Sun } from '@lucide/vue'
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
  signingOut?: boolean
}>()
const emit = defineEmits<{ signOut: [] }>()
const router = useRouter()
const theme = useThemeStore()
theme.initialize()
const initial = computed(() => (props.name || props.email || '?').trim().charAt(0).toUpperCase())
const modes = [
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

        <DropdownMenuSeparator class="menu-separator" />
        <DropdownMenuLabel class="menu-heading">Modo</DropdownMenuLabel>
        <DropdownMenuRadioGroup v-model="theme.preference">
          <DropdownMenuRadioItem
            v-for="option in modes"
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

        <DropdownMenuItem class="menu-item" @select="router.push('/dashboard/settings#apariencia')">
          <span class="menu-icon"><Palette :size="16" aria-hidden="true" /></span>
          Tema y temporada
        </DropdownMenuItem>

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
