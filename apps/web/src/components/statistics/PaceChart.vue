<script setup lang="ts">
import { computed, ref } from 'vue'
import { drawValue } from '../../lib/chartMath'

// Cómo se fue acumulando el período, día a día, contra el anterior entero (a trazos). Al pasar por
// encima, o con las flechas, una guía dice lo que se llevaba ese día en cada uno.
const props = defineProps<{
  /** Lo que se llevaba al terminar cada día, hasta hoy. */
  current: bigint[]
  /** El anterior entero; null si no se sabe o no hubo nada. */
  previous: bigint[] | null
  /** Cuántos días ocupa la gráfica. */
  length: number
  ends: readonly [string, string]
  /** Cómo se llaman: «este mes», «noviembre». */
  name: string
  previousName: string
  label: string
  dayAt: (index: number) => string
  money: (value: bigint) => string
}>()

const top = computed(() => {
  const highest = Math.max(
    drawValue(props.current[props.current.length - 1] ?? 0n),
    drawValue(props.previous?.[props.previous.length - 1] ?? 0n),
  )
  return highest * 1.12 || 1
})
const x = (index: number) => (index / Math.max(1, props.length - 1)) * 100
const y = (value: bigint) => 100 - (drawValue(value) / top.value) * 100
const path = (values: bigint[]) =>
  values.map((v, i) => `${i ? 'L' : 'M'}${x(i).toFixed(2)},${y(v).toFixed(2)}`).join(' ')
const line = computed(() => path(props.current))
const dashed = computed(() => (props.previous ? path(props.previous) : ''))
const last = computed(() => props.current.length - 1)
const dot = computed(() => ({
  left: `${x(last.value)}%`,
  top: `${y(props.current[last.value] ?? 0n)}%`,
}))

const at = ref<number | null>(null)
const read = computed(() => {
  if (at.value === null) return null
  const i = at.value
  const now = props.current[i]
  const then = props.previous?.[i]
  return {
    day: props.dayAt(i),
    x: x(i),
    marks: [now, then].flatMap((v) => (v === undefined ? [] : [y(v)])),
    now: now === undefined ? null : props.money(now),
    before: then === undefined ? null : props.money(then),
  }
})
const furthest = computed(() => Math.max(last.value, (props.previous?.length ?? 0) - 1))
function onMove(event: PointerEvent) {
  const box = (event.currentTarget as HTMLElement).getBoundingClientRect()
  if (!box.width) return
  const ratio = (event.clientX - box.left) / box.width
  at.value = Math.min(furthest.value, Math.max(0, Math.round(ratio * (props.length - 1))))
}
function onKey(event: KeyboardEvent) {
  const by = event.key === 'ArrowLeft' ? -1 : event.key === 'ArrowRight' ? 1 : 0
  if (by) {
    event.preventDefault()
    at.value = Math.min(furthest.value, Math.max(0, (at.value ?? last.value + 1) + by))
  } else if (event.key === 'Escape') at.value = null
}
</script>

<template>
  <figure class="pace">
    <div
      class="pace-plot"
      tabindex="0"
      role="img"
      :aria-label="label"
      @pointermove="onMove"
      @pointerdown="onMove"
      @pointerleave="at = null"
      @blur="at = null"
      @keydown="onKey"
    >
      <svg viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden="true">
        <path v-if="dashed" class="pace-before" :d="dashed" vector-effect="non-scaling-stroke" />
        <path :key="line" class="pace-line" :d="line" vector-effect="non-scaling-stroke" />
      </svg>
      <span :key="line" class="pace-dot" :style="dot" aria-hidden="true" />
      <template v-if="read">
        <span class="pace-guide" :style="{ left: `${read.x}%` }" aria-hidden="true" />
        <span
          v-for="(mark, i) in read.marks"
          :key="i"
          class="pace-mark"
          :style="{ left: `${read.x}%`, top: `${mark}%` }"
          aria-hidden="true"
        />
        <div
          class="chart-tip pace-tip"
          :class="{ 'is-left': read.x > 55 }"
          :style="{ left: `${read.x}%` }"
        >
          <strong>{{ read.day }}</strong>
          <span v-if="read.now" class="tip-row tabular">
            <i class="key" aria-hidden="true" />{{ read.now }}<small>{{ name }}</small>
          </span>
          <span v-if="read.before" class="tip-row tabular">
            <i class="key is-dashed" aria-hidden="true" />{{ read.before
            }}<small>{{ previousName }}</small>
          </span>
        </div>
      </template>
    </div>
    <figcaption>
      <span>{{ ends[0] }}</span>
      <span v-if="previous" class="pace-key">
        <i class="key is-dashed" aria-hidden="true" />{{ previousName }}
      </span>
      <span>{{ ends[1] }}</span>
    </figcaption>
    <p class="visually-hidden" aria-live="polite">
      <template v-if="read">
        {{ read.day }}<template v-if="read.now">, {{ name }}: {{ read.now }}</template
        ><template v-if="read.before">, {{ previousName }}: {{ read.before }}</template>
      </template>
    </p>
  </figure>
</template>
