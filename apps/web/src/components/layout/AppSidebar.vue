<script setup lang="ts">
import { PanelLeftClose, PanelLeftOpen, Plus } from '@lucide/vue'
import PistoLogo from '../PistoLogo.vue'
import { dailyLinks, manageLinks, settingsLink } from '../../layouts/navigation'

defineProps<{ collapsed: boolean; canWrite: boolean }>()
defineEmits<{ toggle: []; newMovement: [] }>()
</script>

<template>
  <aside class="sidebar" :class="{ 'is-collapsed': collapsed }">
    <RouterLink class="brand sidebar-brand" to="/dashboard" aria-label="Pisto, inicio">
      <PistoLogo :mark="collapsed ? 'isotype' : 'wordmark'" />
    </RouterLink>

    <button
      v-if="canWrite"
      type="button"
      class="btn btn-primary sidebar-new"
      :title="collapsed ? 'Nuevo movimiento' : undefined"
      :aria-label="collapsed ? 'Nuevo movimiento' : undefined"
      @click="$emit('newMovement')"
    >
      <Plus :size="20" aria-hidden="true" />
      <span class="sidebar-label">Nuevo movimiento</span>
    </button>

    <nav class="sidebar-nav" aria-label="Menú principal">
      <p class="sidebar-heading">Diario</p>
      <RouterLink
        v-for="link in dailyLinks"
        :key="link.to"
        :to="link.to"
        class="nav-item"
        :exact-active-class="link.exact ? 'is-active' : undefined"
        :active-class="link.exact ? undefined : 'is-active'"
        :title="collapsed ? link.label : undefined"
        :aria-label="collapsed ? link.label : undefined"
      >
        <component :is="link.icon" :size="20" aria-hidden="true" />
        <span class="sidebar-label">{{ link.label }}</span>
      </RouterLink>
      <p class="sidebar-heading">Gestionar</p>
      <RouterLink
        v-for="link in manageLinks"
        :key="link.to"
        :to="link.to"
        class="nav-item"
        active-class="is-active"
        :title="collapsed ? link.label : undefined"
        :aria-label="collapsed ? link.label : undefined"
      >
        <component :is="link.icon" :size="20" aria-hidden="true" />
        <span class="sidebar-label">{{ link.label }}</span>
      </RouterLink>
    </nav>

    <div class="sidebar-foot">
      <RouterLink
        :to="settingsLink.to"
        class="nav-item"
        active-class="is-active"
        :title="collapsed ? settingsLink.label : undefined"
        :aria-label="collapsed ? settingsLink.label : undefined"
      >
        <component :is="settingsLink.icon" :size="20" aria-hidden="true" />
        <span class="sidebar-label">{{ settingsLink.label }}</span>
      </RouterLink>
      <button
        type="button"
        class="nav-item sidebar-toggle"
        :aria-expanded="!collapsed"
        :aria-label="collapsed ? 'Desplegar el menú lateral' : 'Plegar el menú lateral'"
        :title="collapsed ? 'Desplegar el menú lateral' : undefined"
        @click="$emit('toggle')"
      >
        <component :is="collapsed ? PanelLeftOpen : PanelLeftClose" :size="20" aria-hidden="true" />
        <span class="sidebar-label">Plegar menú</span>
      </button>
    </div>
  </aside>
</template>
