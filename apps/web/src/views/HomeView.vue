<script setup lang="ts">
const foundations = [
  'Cliente web con Vue 3 y TypeScript',
  'API REST con NestJS y Fastify',
  'Cliente Android con Flutter',
  'Persistencia PostgreSQL preparada para Supabase',
]
</script>

<template>
  <section class="hero">
    <p class="eyebrow">Fundación técnica</p>
    <h1>Tu dinero, con una estructura que controlas.</h1>
    <p class="hero-copy">
      La base del proyecto está lista. El siguiente hito será definir el modelo financiero y la
      autenticación multiusuario.
    </p>

    <ul class="foundation-list">
      <li v-for="foundation in foundations" :key="foundation">{{ foundation }}</li>
    </ul>
  </section>
</template>
