<script setup lang="ts">
import { computed, ref } from 'vue'
import { compactAmount, drawValue, niceAxis } from '../../lib/chartMath'
import { formatAmount } from '../../lib/money'
import { axisLabel, periodCaption } from '../../lib/statsPeriods'
import type { Granularity, SeriesPoint } from '../../lib/statistics'

// Ingresos (verde) y gastos (tinta) por tramo, con eje, rejilla tenue y selección: tocar un
// tramo da su detalle. Todo es HTML/CSS para que el texto conserve su tamaño en cualquier ancho.
const props = defineProps<{
  points: SeriesPoint[]
  granularity: Granularity
  currency: string
  modelValue: number | null
}>()
const emit = defineEmits<{ 'update:modelValue': [value: number | null] }>()

const maximum = computed(() =>
  props.points.reduce((top, p) => {
    const bigger = p.income > p.expense ? p.income : p.expense
    return bigger > top ? bigger : top
  }, 0n),
)
const axis = computed(() => niceAxis(drawValue(maximum.value)))
const ticks = computed(() => {
  const list: number[] = []
  for (let v = 0; v <= axis.value.top + 1e-9; v += axis.value.interval) list.push(v)
  return list
})
const ratio = (amount: bigint) => Math.min(1, drawValue(amount) / axis.value.top)
const height = (amount: bigint) => `${Math.max(ratio(amount) * 100, amount > 0n ? 1.5 : 0)}%`
const every = computed(() => Math.max(1, Math.ceil(props.points.length / 8)))
const roving = computed(() => props.modelValue ?? 0)
const buttons = ref<HTMLButtonElement[]>([])

const label = (point: SeriesPoint) =>
  `${periodCaption(point.period, props.granularity)}: ingresos ${formatAmount(point.income, props.currency)}, gastos ${formatAmount(point.expense, props.currency)}`

function pick(index: number) {
  emit('update:modelValue', props.modelValue === index ? null : index)
}
function onKey(event: KeyboardEvent, index: number) {
  const last = props.points.length - 1
  const jump: Record<string, number> = {
    ArrowLeft: index - 1,
    ArrowRight: index + 1,
    Home: 0,
    End: last,
  }
  const target = jump[event.key]
  if (target === undefined) return
  event.preventDefault()
  const next = Math.min(last, Math.max(0, target))
  buttons.value[next]?.focus()
  emit('update:modelValue', next)
}
</script>

<template>
  <div class="flow">
    <div class="flow-y" aria-hidden="true">
      <span
        v-for="tick in ticks"
        :key="tick"
        class="tabular"
        :style="{ bottom: `${(tick / axis.top) * 100}%` }"
      >
        {{ compactAmount(tick) }}
      </span>
    </div>
    <div class="flow-plot" role="group" aria-label="Ingresos y gastos por tramo">
      <span
        v-for="tick in ticks"
        :key="`g${tick}`"
        class="flow-grid"
        :style="{ bottom: `${(tick / axis.top) * 100}%` }"
        aria-hidden="true"
      />
      <div
        class="flow-cols"
        :style="{ gridTemplateColumns: `repeat(${points.length}, minmax(0, 1fr))` }"
      >
        <button
          v-for="(point, index) in points"
          :key="point.period.getTime()"
          :ref="(el) => (buttons[index] = el as HTMLButtonElement)"
          type="button"
          class="flow-col"
          :class="{
            'is-selected': modelValue === index,
            'is-dim': modelValue !== null && modelValue !== index,
          }"
          :aria-label="label(point)"
          :aria-pressed="modelValue === index"
          :tabindex="index === roving ? 0 : -1"
          @click="pick(index)"
          @keydown="onKey($event, index)"
        >
          <span class="flow-bar is-income" :style="{ '--h': height(point.income), '--i': index }" />
          <span
            class="flow-bar is-expense"
            :style="{ '--h': height(point.expense), '--i': index }"
          />
        </button>
      </div>
    </div>
    <div class="flow-x tabular" aria-hidden="true">
      <span
        v-for="(point, index) in points"
        :key="`x${point.period.getTime()}`"
        :style="{ gridColumn: index + 1 }"
      >
        {{ index % every === 0 ? axisLabel(point.period, granularity) : '' }}
      </span>
    </div>
  </div>
</template>
