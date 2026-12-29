<script setup lang="ts">
import { computed } from 'vue'
import { PanelLeftClose, PanelLeftOpen, Plus } from '@lucide/vue'
import PistoLogo from '../PistoLogo.vue'
import NavGlyph from './NavGlyph.vue'
import { dailyLinks, inboxLink, manageLinks, settingsLink } from '../../layouts/navigation'
import { useInboxStore } from '../../stores/inbox'

const props = defineProps<{ collapsed: boolean; canWrite: boolean }>()
defineEmits<{ toggle: []; newMovement: [] }>()
const inbox = useInboxStore()
const groups = computed(() => [
  { title: 'Diario', links: [...dailyLinks, ...(props.canWrite ? [inboxLink] : [])] },
  { title: 'Gestionar', links: manageLinks },
])
/** Cuántos avisos esperan, junto a su nombre. */
const waiting = (to: string) => (to === inboxLink.to ? inbox.count : 0)
const nameOf = (to: string, label: string) =>
  waiting(to) ? `${label}, ${waiting(to)} en espera` : label
</script>

<template>
  <aside class="sidebar" :class="{ 'is-collapsed': collapsed }">
    <RouterLink class="brand sidebar-brand" to="/dashboard" aria-label="Pisto, inicio">
      <PistoLogo :mark="collapsed ? 'isotype' : 'wordmark'" seasonal />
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
      <template v-for="group in groups" :key="group.title">
        <p class="sidebar-heading">{{ group.title }}</p>
        <RouterLink
          v-for="link in group.links"
          :key="link.to"
          :to="link.to"
          class="nav-item"
          :exact-active-class="link.exact ? 'is-active' : undefined"
          :active-class="link.exact ? undefined : 'is-active'"
          :title="collapsed ? link.label : undefined"
          :aria-label="collapsed || waiting(link.to) ? nameOf(link.to, link.label) : undefined"
        >
          <NavGlyph v-if="link.glyph" :name="link.glyph" :size="22" />
          <component :is="link.icon" v-else :size="22" :stroke-width="1.8" aria-hidden="true" />
          <span class="sidebar-label">{{ link.label }}</span>
          <Transition name="nav-count">
            <span v-if="waiting(link.to)" class="nav-count tabular">{{ waiting(link.to) }}</span>
          </Transition>
        </RouterLink>
      </template>
    </nav>

    <div class="sidebar-foot">
      <RouterLink
        :to="settingsLink.to"
        class="nav-item"
        active-class="is-active"
        :title="collapsed ? settingsLink.label : undefined"
        :aria-label="collapsed ? settingsLink.label : undefined"
      >
        <component :is="settingsLink.icon" :size="22" :stroke-width="1.8" aria-hidden="true" />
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
        <component
          :is="collapsed ? PanelLeftOpen : PanelLeftClose"
          :size="22"
          :stroke-width="1.8"
          aria-hidden="true"
        />
        <span class="sidebar-label">Plegar menú</span>
      </button>
    </div>
  </aside>
</template>
