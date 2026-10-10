<script setup lang="ts">
// Pila de monedas con una marca amarilla: la misma ilustración de los estados vacíos de la app móvil.
</script>

<template>
  <svg class="illustration" viewBox="0 0 160 120" width="160" height="120" aria-hidden="true">
    <ellipse cx="80" cy="104" rx="52" ry="8" fill="var(--color-surface-muted)" />
    <g fill="var(--color-surface-muted)" stroke="var(--color-muted)" stroke-width="3">
      <path d="M44 84v-9c0-6 16-11 36-11s36 5 36 11v9c0 6-16 11-36 11S44 90 44 84Z" />
      <path d="M44 66v-9c0-6 16-11 36-11s36 5 36 11v9c0 6-16 11-36 11S44 72 44 66Z" />
      <path d="M44 48v-9c0-6 16-11 36-11s36 5 36 11v9c0 6-16 11-36 11S44 54 44 48Z" />
      <ellipse cx="80" cy="39" rx="36" ry="11" />
    </g>
    <ellipse
      cx="80"
      cy="39"
      rx="17"
      ry="5"
      fill="none"
      stroke="var(--color-primary)"
      stroke-width="4"
    />
    <g stroke="var(--color-border)" stroke-width="3" stroke-linecap="round">
      <path d="M26 30h8M30 26v8M134 44h8M138 40v8" />
    </g>
  </svg>
</template>
