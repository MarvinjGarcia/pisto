<script setup lang="ts">
import { Archive, ChevronDown } from '@lucide/vue'

// Lo archivado, en una línea que lo abre («2 archivadas»).
defineProps<{ label: string }>()
const open = defineModel<boolean>('open', { required: true })
</script>

<template>
  <section class="list-group">
    <button type="button" class="fold-line" :aria-expanded="open" @click="open = !open">
      <Archive :size="17" aria-hidden="true" />
      <span class="tabular">{{ label }}</span>
      <ChevronDown class="row-chevron" :class="{ 'is-open': open }" :size="18" aria-hidden="true" />
    </button>
    <div class="fold" :class="{ 'is-open': open }" :inert="!open">
      <ul class="account-list">
        <slot />
      </ul>
    </div>
  </section>
</template>
