<script setup lang="ts">
import type { Component } from 'vue'
import { RouterLink } from 'vue-router'
import { ChevronRight } from '@lucide/vue'

// Una fila que se toca: qué hace, en una línea, y cómo está ahora. Va dentro de una `.row-card`.
defineProps<{
  icon?: Component
  title: string
  hint?: string
  value?: string
  /** Hace algo aquí mismo, sin abrir nada: sin flecha. */
  plain?: boolean
  busy?: boolean
  /** Adónde lleva; sin él, es un botón. */
  to?: string
}>()
</script>

<template>
  <component
    :is="to ? RouterLink : 'button'"
    :type="to ? undefined : 'button'"
    :to="to"
    class="action-row"
    :aria-busy="busy || undefined"
  >
    <component :is="icon" v-if="icon" :size="20" aria-hidden="true" />
    <span class="action-text">
      <strong>{{ title }}</strong>
      <small v-if="hint">{{ hint }}</small>
    </span>
    <span v-if="value" class="action-value">{{ value }}</span>
    <span v-if="busy" class="spinner" aria-hidden="true" />
    <ChevronRight v-else-if="!plain" :size="18" aria-hidden="true" />
  </component>
</template>
