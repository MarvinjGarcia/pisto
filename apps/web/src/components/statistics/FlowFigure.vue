<script setup lang="ts">
import { computed, toRef } from 'vue'
import { useCountUp } from '../../composables/useCountUp'
import { formatAmount } from '../../lib/money'

// Entró, Salió o Quedó: la cifra cuenta desde lo que se veía hasta lo nuevo. Las dos primeras se tocan
// para elegir de qué se habla debajo.
const props = defineProps<{
  label: string
  value: bigint
  currency: string
  hidden: boolean
  tone?: 'income' | 'negative'
  /** Cómo va frente al anterior («L 860.00 más que…»), al pasar por encima. */
  hint?: string
  /** Si se puede elegir, si lo está. */
  selected?: boolean | null
}>()
defineEmits<{ select: [] }>()
const shown = useCountUp(toRef(props, 'value'), { follow: true, duration: 900 })
const money = (value: bigint) => (props.hidden ? '••••' : formatAmount(value, props.currency))
const chooses = computed(() => typeof props.selected === 'boolean')
</script>

<template>
  <component
    :is="chooses ? 'button' : 'div'"
    class="figure"
    :type="chooses ? 'button' : undefined"
    :class="{ 'is-selected': selected }"
    :aria-pressed="chooses ? selected : undefined"
    :title="hint || undefined"
    @click="chooses && $emit('select')"
  >
    <span class="figure-label">{{ label }}</span>
    <span class="figure-value tabular" :class="tone && `is-${tone}`">
      <span aria-hidden="true">{{ money(shown) }}</span>
      <span class="visually-hidden">{{ money(value) }}</span>
    </span>
  </component>
</template>
