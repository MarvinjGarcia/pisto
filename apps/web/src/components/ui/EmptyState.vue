<script setup lang="ts">
import CoinsIllustration from './CoinsIllustration.vue'

defineProps<{ title: string; message?: string; compact?: boolean }>()
</script>

<template>
  <section class="empty-state" :class="{ 'is-compact': compact }">
    <CoinsIllustration v-if="!compact" />
    <h2>{{ title }}</h2>
    <p v-if="message" class="muted">{{ message }}</p>
    <div v-if="$slots.default" class="empty-actions"><slot /></div>
  </section>
</template>
