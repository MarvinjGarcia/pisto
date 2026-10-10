<script setup lang="ts">
import { Ellipsis, Plus } from '@lucide/vue'
import { dailyLinks } from '../../layouts/navigation'

defineProps<{ canWrite: boolean }>()
defineEmits<{ newMovement: []; more: [] }>()
const [home, movements, statistics] = dailyLinks
</script>

<template>
  <nav class="bottom-bar" aria-label="Menú principal">
    <RouterLink
      v-for="link in [home!, movements!]"
      :key="link.to"
      :to="link.to"
      class="bottom-item"
      :exact-active-class="link.exact ? 'is-active' : undefined"
      :active-class="link.exact ? undefined : 'is-active'"
    >
      <component :is="link.icon" :size="22" aria-hidden="true" />
      <span>{{ link.label }}</span>
    </RouterLink>
    <button
      v-if="canWrite"
      type="button"
      class="bottom-add"
      aria-label="Nuevo movimiento"
      @click="$emit('newMovement')"
    >
      <Plus :size="26" aria-hidden="true" />
    </button>
    <RouterLink :to="statistics!.to" class="bottom-item" active-class="is-active">
      <component :is="statistics!.icon" :size="22" aria-hidden="true" />
      <span>{{ statistics!.label }}</span>
    </RouterLink>
    <button type="button" class="bottom-item" aria-haspopup="dialog" @click="$emit('more')">
      <Ellipsis :size="22" aria-hidden="true" />
      <span>Más</span>
    </button>
  </nav>
</template>
