<script setup lang="ts">
import { computed, ref } from 'vue'
import { chartRatio } from '../../lib/chartMath'

// Barras finas de gasto diario. Las de días sin gasto quedan como una marca mínima; la última
// (hoy) usa el color de acción. Al pasar el puntero o con las flechas se lee el día.
const props = defineProps<{
  values: bigint[]
  caption: string
  captionAt: (index: number) => string
  label: string
}>()
const selected = ref<number | null>(null)
const maximum = computed(() => props.values.reduce((a, b) => (b > a ? b : a), 0n))
const bars = computed(() => props.values.map((v) => chartRatio(v, maximum.value)))
const caption = computed(() =>
  selected.value === null ? props.caption : props.captionAt(selected.value),
)

function onMove(event: PointerEvent) {
  const box = (event.currentTarget as HTMLElement).getBoundingClientRect()
  if (!box.width) return
  const ratio = Math.min(0.9999, Math.max(0, (event.clientX - box.left) / box.width))
  selected.value = Math.floor(ratio * props.values.length)
}
function onKey(event: KeyboardEvent) {
  const move = { ArrowLeft: -1, ArrowRight: 1 }[event.key as 'ArrowLeft' | 'ArrowRight']
  if (move) {
    event.preventDefault()
    const current = selected.value ?? props.values.length - 1
    selected.value = Math.min(props.values.length - 1, Math.max(0, current + move))
  } else if (event.key === 'Escape') selected.value = null
}
</script>

<template>
  <div v-if="values.length" class="bars-wrap">
    <div
      class="daily-bars"
      tabindex="0"
      role="img"
      :aria-label="label"
      :style="{ gridTemplateColumns: `repeat(${values.length}, minmax(0, 1fr))` }"
      @pointermove="onMove"
      @pointerleave="selected = null"
      @blur="selected = null"
      @keydown="onKey"
    >
      <span
        v-for="(ratio, index) in bars"
        :key="index"
        class="daily-bar"
        :class="{ 'is-last': index === bars.length - 1, 'is-active': selected === index }"
        :style="{ '--h': `${Math.max(ratio * 100, 3)}%`, '--i': index }"
        aria-hidden="true"
      />
    </div>
    <p class="chart-caption muted" aria-live="polite">{{ caption }}</p>
  </div>
</template>
