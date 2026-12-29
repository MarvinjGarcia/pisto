<script setup lang="ts">
import { computed } from 'vue'
import { ChevronLeft, ChevronRight } from '@lucide/vue'
import { chartRatio } from '../../lib/chartMath'
import { barCaption, barLabel, stepPeriod, type StepSpan } from '../../lib/statsPeriods'

// Las barras de los últimos períodos, que además llevan a cada uno: la que se mira va en tinta, las
// demás en beige. Al llegar los importes suben una tras otra; después se mueven todas a la vez.
const props = defineProps<{
  span: StepSpan
  /** Primer día de cada período, del más antiguo al más reciente. */
  starts: Date[]
  /** Lo de cada uno; `null` mientras carga. */
  amounts: (bigint | null)[]
  selected: Date
  /** El que está en curso, el último al que se llega. */
  current: Date
  now: Date
  money: (value: bigint) => string
}>()
const emit = defineEmits<{ select: [start: Date] }>()

/** Lo más atrás que se llega con la flecha. */
const oldest = new Date(2000, 0, 1)
const names = {
  week: ['Semana anterior', 'Semana siguiente'],
  month: ['Mes anterior', 'Mes siguiente'],
  year: ['Año anterior', 'Año siguiente'],
}
const top = computed(() =>
  props.amounts.reduce<bigint>((max, amount) => (amount && amount > max ? amount : max), 0n),
)
const bars = computed(() =>
  props.starts.map((start, i) => {
    const amount = props.amounts[i] ?? null
    return {
      start,
      amount,
      label: barLabel(props.span, start),
      caption: barCaption(props.span, start, props.now),
      text: amount === null ? '' : props.money(amount),
      height: amount === null ? 0 : chartRatio(amount, top.value),
      selected: start.getTime() === props.selected.getTime(),
    }
  }),
)
const before = computed(() => stepPeriod(props.span, props.selected, -1))
const after = computed(() => stepPeriod(props.span, props.selected, 1))
</script>

<template>
  <div class="period-bars">
    <button
      type="button"
      class="icon-button"
      :aria-label="names[span][0]"
      :title="names[span][0]"
      :disabled="before < oldest"
      @click="emit('select', before)"
    >
      <ChevronLeft :size="20" aria-hidden="true" />
    </button>
    <div class="period-track" role="group" aria-label="Períodos">
      <button
        v-for="(bar, i) in bars"
        :key="bar.start.getTime()"
        type="button"
        class="period-bar"
        :class="{ 'is-selected': bar.selected, 'is-waiting': bar.amount === null }"
        :style="{ '--h': bar.height, '--i': i }"
        :aria-pressed="bar.selected"
        :aria-label="bar.text ? `${bar.caption}: ${bar.text}` : bar.caption"
        @click="emit('select', bar.start)"
      >
        <span class="period-fill">
          <i aria-hidden="true" />
          <span v-if="bar.text" class="chart-tip tabular" aria-hidden="true">{{ bar.text }}</span>
        </span>
        <span class="period-name">{{ bar.label }}</span>
      </button>
    </div>
    <button
      type="button"
      class="icon-button"
      :aria-label="names[span][1]"
      :title="names[span][1]"
      :disabled="after > current"
      @click="emit('select', after)"
    >
      <ChevronRight :size="20" aria-hidden="true" />
    </button>
  </div>
</template>
