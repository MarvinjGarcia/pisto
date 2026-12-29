<script setup lang="ts">
import { onBeforeUnmount, onMounted, ref } from 'vue'

// El marco de una muestra. Espera quieta hasta que se ve y entonces se mueve: así las barras suben y las
// tarjetas se abren delante de quien lee, no antes de llegar. Es decorativa: el texto de al lado cuenta
// lo mismo, y por eso va oculta a la tecnología de apoyo y sin foco.
const frame = ref<HTMLElement | null>(null)
const seen = ref(false)
let watcher: IntersectionObserver | undefined
onMounted(() => {
  if (typeof IntersectionObserver === 'undefined') {
    seen.value = true
    return
  }
  watcher = new IntersectionObserver(
    (entries) => {
      if (!entries.some((entry) => entry.isIntersecting)) return
      seen.value = true
      watcher?.disconnect()
    },
    { threshold: 0.3 },
  )
  watcher.observe(frame.value!)
})
onBeforeUnmount(() => watcher?.disconnect())
</script>

<template>
  <figure ref="frame" class="shot" :class="{ 'is-waiting': !seen }" aria-hidden="true" inert>
    <slot :seen="seen" />
  </figure>
</template>
