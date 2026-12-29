<script lang="ts">
/** Curvas de nivel alrededor de una «cima», como en la app: nueve anillos irregulares. */
const contours = Array.from({ length: 9 }, (_, index) => {
  const level = index + 1
  const points = Array.from({ length: 73 }, (__, step) => {
    const angle = (step / 72) * 2 * Math.PI
    const wobble = 1 + 0.12 * Math.sin(angle * 3 + level * 0.7) + 0.06 * Math.cos(angle * 5 - level)
    const radius = level * 17 * wobble
    return `${(Math.cos(angle) * radius).toFixed(1)},${(Math.sin(angle) * 0.78 * radius).toFixed(1)}`
  })
  return `M${points.join('L')}Z`
})
const waves = Array.from({ length: 6 }, (_, index) => {
  const y = 50 + index * 20
  return `M35 ${y}C60 ${y - 65} 80 ${y + 65} 103 ${y - 15}`
})
/** Los que se repiten en mosaico: el tamaño de la pieza y su giro. */
const tiles: Record<string, { width: number; height: number; transform?: string }> = {
  grid: { width: 18, height: 18 },
  stripes: { width: 7, height: 7 },
  diagonal: { width: 17, height: 17, transform: 'rotate(45)' },
  dots: { width: 16, height: 16 },
  mesh: { width: 11, height: 22 },
  monogram: { width: 36, height: 60 },
}
</script>

<script setup lang="ts">
import { computed, useId } from 'vue'

// El fondo que la persona eligió para la tarjeta de una cuenta (curvas, ondas, puntos…), muy suave y en
// el color del texto. Los mismos dibujos que la app móvil (`account_wallet.dart`).
const props = defineProps<{ design?: string | null }>()
const id = useId()
const tile = computed(() => tiles[props.design ?? ''])
const drawn = computed(
  () => !!tile.value || ['topo', 'waves', 'rings'].includes(props.design ?? ''),
)
</script>

<template>
  <svg v-if="drawn" class="card-pattern" width="100%" height="100%" aria-hidden="true">
    <template v-if="tile">
      <defs>
        <pattern
          :id="`${id}-tile`"
          :width="tile.width"
          :height="tile.height"
          patternUnits="userSpaceOnUse"
          :patternTransform="tile.transform"
        >
          <path v-if="design === 'grid'" d="M17.5 0V18M0 17.5H18" />
          <path v-else-if="design === 'stripes'" d="M0 5.5H7" />
          <path v-else-if="design === 'diagonal'" d="M.5 0V17" />
          <circle v-else-if="design === 'dots'" cx="8" cy="8" r="1.6" class="is-solid" />
          <template v-else-if="design === 'mesh'">
            <circle cx="3" cy="5.5" r="1.5" class="is-solid" />
            <circle cx="8.5" cy="16.5" r="1.5" class="is-solid" />
          </template>
          <template v-else>
            <text x="4" y="22" transform="rotate(-15 4 22)">p</text>
            <text x="22" y="52" transform="rotate(-15 22 52)">p</text>
          </template>
        </pattern>
        <linearGradient :id="`${id}-fade`" x1="0" y1="1" x2="1" y2="0">
          <stop offset="0.25" stop-color="#fff" stop-opacity="0" />
          <stop offset="1" stop-color="#fff" />
        </linearGradient>
        <mask :id="`${id}-mask`">
          <rect width="100%" height="100%" :fill="`url(#${id}-fade)`" />
        </mask>
      </defs>
      <rect
        :x="design === 'dots' ? '52%' : 0"
        width="100%"
        height="100%"
        :fill="`url(#${id}-tile)`"
        :mask="design === 'mesh' ? `url(#${id}-mask)` : undefined"
      />
    </template>
    <svg v-else-if="design === 'topo'" x="78%" y="30%" overflow="visible">
      <path v-for="(path, index) in contours" :key="index" :d="path" />
    </svg>
    <svg v-else-if="design === 'waves'" viewBox="0 0 100 200" preserveAspectRatio="none">
      <path v-for="path in waves" :key="path" :d="path" vector-effect="non-scaling-stroke" />
    </svg>
    <svg v-else x="100%" y="100%" overflow="visible">
      <circle v-for="n in 4" :key="n" :cx="52 - n * 22" cy="10" :r="96 + n * 14" />
    </svg>
  </svg>
</template>
