<script setup lang="ts">
// El marco común del acceso y de la recuperación: una tarjeta centrada y la frase de marca debajo.
import { tagline } from '../../lib/brand'

defineProps<{ title: string; lead: string }>()
</script>

<template>
  <section class="auth-page" aria-labelledby="auth-title">
    <div class="auth-card">
      <h1 id="auth-title">{{ title }}</h1>
      <p class="auth-lead">{{ lead }}</p>
      <slot />
    </div>
    <p class="auth-tagline">{{ tagline }}</p>
  </section>
</template>
