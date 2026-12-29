<script setup lang="ts">
import type { Component } from 'vue'
import { ChevronRight } from '@lucide/vue'

// Una sugerencia que no corre prisa («2 cuentas sin tipo»): qué pasa, por qué conviene y adónde lleva.
// Para lo que sí espera algo de la persona está el aviso ámbar de «Por confirmar».
defineProps<{ title: string; message: string; icon: Component }>()
defineEmits<{ open: [] }>()
</script>

<template>
  <div class="hint-banner">
    <button type="button" @click="$emit('open')">
      <component :is="icon" :size="22" aria-hidden="true" />
      <span>
        <strong>{{ title }}</strong>
        <small>{{ message }}</small>
      </span>
      <ChevronRight :size="20" aria-hidden="true" />
    </button>
    <slot />
  </div>
</template>
