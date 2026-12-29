<script setup lang="ts">
import { ref } from 'vue'
import { useSeen } from '../../composables/useSeen'

// El marco de una muestra. Espera quieta hasta que se ve y entonces se mueve: así las barras suben y las
// tarjetas se abren delante de quien lee, no antes de llegar. Es decorativa: el texto de al lado cuenta
// lo mismo, y por eso va oculta a la tecnología de apoyo y sin foco.
const frame = ref<HTMLElement | null>(null)
const seen = useSeen(frame)
</script>

<template>
  <figure ref="frame" class="shot" :class="{ 'is-waiting': !seen }" aria-hidden="true" inert>
    <slot :seen="seen" />
  </figure>
</template>
