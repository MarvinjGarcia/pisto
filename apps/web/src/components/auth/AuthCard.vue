<script setup lang="ts">
// El marco común del acceso, la recuperación y el permiso a otras apps. En el teléfono, solo la tarjeta;
// con sitio, al lado va la marca con sus tarjetas en abanico.
import { tagline } from '../../lib/brand'
import PistoLogo from '../PistoLogo.vue'

defineProps<{ title: string; lead?: string }>()
</script>

<template>
  <section class="auth-page" aria-labelledby="auth-title">
    <div class="auth-frame">
      <div class="auth-side" aria-hidden="true">
        <p>{{ tagline }}</p>
        <div class="auth-fan">
          <span class="auth-fan-card"><i /></span>
          <span class="auth-fan-card"><i /></span>
          <span class="auth-fan-card"><PistoLogo mark="isotype" /><i /></span>
        </div>
      </div>
      <div class="auth-card">
        <h1 id="auth-title">{{ title }}</h1>
        <p v-if="lead" class="auth-lead">{{ lead }}</p>
        <slot />
      </div>
    </div>
    <p class="auth-tagline">{{ tagline }}</p>
  </section>
</template>
