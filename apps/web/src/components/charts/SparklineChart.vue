<script setup lang="ts">
import { computed, ref } from 'vue'
import { drawValue } from '../../lib/chartMath'

// Tendencia en una línea de 2 px sin ejes. Al pasar el puntero (o con las flechas) un punto
// marca el día y el texto de debajo da su valor; sin tocar muestra `caption`.
const props = defineProps<{
  values: bigint[]
  caption: string
  captionAt: (index: number) => string
  label: string
}>()
const selected = ref<number | null>(null)
const n = computed(() => props.values.length)
const geometry = computed(() => {
  const values = props.values.map(drawValue)
  const lo = Math.min(...values)
  const hi = Math.max(...values)
  const pad = hi === lo ? Math.max(1, Math.abs(hi) * 0.05) : (hi - lo) * 0.14
  const min = lo - pad
  const span = hi + pad - min
  const points = values.map(
    (v, i) => [(i / (values.length - 1)) * 100, 100 - ((v - min) / span) * 100] as const,
  )
  const line = points
    .map(([x, y], i) => `${i ? 'L' : 'M'}${x.toFixed(2)},${y.toFixed(2)}`)
    .join(' ')
  return { points, line, area: `${line} L100,100 L0,100 Z` }
})
const focus = computed(() => selected.value ?? n.value - 1)
const dot = computed(() => geometry.value.points[focus.value] ?? [100, 50])
const caption = computed(() =>
  selected.value === null ? props.caption : props.captionAt(selected.value),
)

function onMove(event: PointerEvent) {
  const box = (event.currentTarget as HTMLElement).getBoundingClientRect()
  if (!box.width || n.value < 2) return
  const ratio = Math.min(1, Math.max(0, (event.clientX - box.left) / box.width))
  selected.value = Math.round(ratio * (n.value - 1))
}
function onKey(event: KeyboardEvent) {
  if (n.value < 2) return
  const move = { ArrowLeft: -1, ArrowRight: 1 }[event.key as 'ArrowLeft' | 'ArrowRight']
  if (move) {
    event.preventDefault()
    selected.value = Math.min(n.value - 1, Math.max(0, focus.value + move))
  } else if (event.key === 'Escape') selected.value = null
}
</script>

<template>
  <div v-if="n >= 2" class="sparkline-wrap">
    <div
      class="sparkline"
      tabindex="0"
      role="img"
      :aria-label="label"
      @pointermove="onMove"
      @pointerleave="selected = null"
      @blur="selected = null"
      @keydown="onKey"
    >
      <svg viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden="true">
        <path class="spark-area" :d="geometry.area" />
        <path
          class="spark-line"
          :d="geometry.line"
          pathLength="1"
          vector-effect="non-scaling-stroke"
        />
      </svg>
      <span
        class="spark-dot"
        :style="{ left: `${dot[0]}%`, top: `${dot[1]}%` }"
        aria-hidden="true"
      />
    </div>
    <p class="chart-caption muted" aria-live="polite">{{ caption }}</p>
  </div>
</template>
