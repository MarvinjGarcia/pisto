<script setup lang="ts">
import { onBeforeUnmount, ref, watch } from 'vue'
import { prefersReducedMotion } from '../../composables/useCountUp'
import { useSeen } from '../../composables/useSeen'
import { useThemeStore } from '../../stores/theme'

// El teléfono de la portada. Lo de dentro son capturas de la app móvil de verdad con datos inventados
// (`tools/landing-phone.mjs` las vuelve a tomar), en claro y en oscuro. Al verse anota un café una vez:
// toca Registrar, sube la hoja, elige Café, guarda y la Billetera ya lo cuenta. Sin movimiento se ve
// directamente el final, y las demás imágenes ni se bajan.
type Shot = 'wallet' | 'entry' | 'coffee' | 'saved'
const theme = useThemeStore()
const shot = (name: Shot) => `/phone/${name}-${theme.dark ? 'dark' : 'light'}.webp`

const still = prefersReducedMotion()
/** 1: toca Registrar · 2: sube la hoja · 3: toca Café · 4: toca Guardar · 5: baja la hoja. */
const step = ref(still ? 5 : 0)
const taps: Record<number, string> = {
  1: 'left: 50%; top: 91.8%',
  3: 'left: 31.9%; top: 42.9%',
  4: 'left: 63.7%; top: 93.6%',
}
const phone = ref<HTMLElement | null>(null)
const seen = useSeen(phone)
const timers: ReturnType<typeof setTimeout>[] = []
let gone = false
watch(seen, async () => {
  if (still) return
  // Con todas ya bajadas: ninguna aparece a medio cargar.
  await Promise.allSettled(
    (['wallet', 'entry', 'coffee', 'saved'] as const).map((name) => {
      const image = new Image()
      image.src = shot(name)
      return image.decode?.()
    }),
  )
  if (gone) return
  ;[1100, 1500, 2700, 4000, 4400].forEach((wait, index) =>
    timers.push(setTimeout(() => (step.value = index + 1), wait)),
  )
})
onBeforeUnmount(() => {
  gone = true
  timers.forEach(clearTimeout)
})
</script>

<template>
  <figure ref="phone" class="phone" aria-hidden="true" inert>
    <div class="phone-screen">
      <img :src="shot(step > 3 ? 'saved' : 'wallet')" width="700" height="1555" alt="" />
      <template v-if="!still">
        <div class="phone-scrim" :class="{ 'is-on': step > 1 && step < 5 }" />
        <div class="phone-sheet" :class="{ 'is-up': step > 1 && step < 5 }">
          <img :src="shot(step > 2 ? 'coffee' : 'entry')" width="700" height="1555" alt="" />
        </div>
        <i v-if="taps[step]" :key="step" class="phone-tap" :style="taps[step]" />
      </template>
      <div class="phone-status">
        <span>10:24</span>
        <i class="phone-camera" />
        <svg viewBox="0 0 48 14" focusable="false">
          <path d="M8 12.5 1 4.6a10.6 10.6 0 0 1 14 0Z" />
          <path d="M29 2v10.5H18.5Z" />
          <rect x="33" y="3" width="13" height="8.5" rx="2.5" />
          <rect x="46.6" y="5.6" width="1.4" height="3.3" rx=".7" />
        </svg>
      </div>
      <i class="phone-gesture" />
    </div>
  </figure>
</template>
