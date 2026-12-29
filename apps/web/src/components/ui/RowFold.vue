<script setup lang="ts">
import type { Component } from 'vue'
import { ChevronDown } from '@lucide/vue'

// Una fila que se despliega: lo que conviene tener a mano sin que ocupe la pantalla.
defineProps<{ icon: Component; title: string; open?: boolean }>()
</script>

<template>
  <details class="row-fold" :open="open">
    <summary class="action-row">
      <component :is="icon" :size="20" aria-hidden="true" />
      <strong class="action-text">{{ title }}</strong>
      <ChevronDown class="row-chevron" :size="18" aria-hidden="true" />
    </summary>
    <div class="row-fold-body"><slot /></div>
  </details>
</template>
