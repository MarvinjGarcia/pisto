<script setup lang="ts">
import { computed } from 'vue'
import { brandV3 } from './brand-v3.generated'

const props = withDefaults(defineProps<{
  height?: number
  isotype?: boolean
  season?: string | null
  accessoryOpacity?: number
}>(), { height: 28, isotype: false, season: null, accessoryOpacity: 1 })

const layers = computed(() => {
  const season = props.season
  if (season === 'patrio' || season === 'navidad' || season === 'verano') return brandV3.seasons[season]
  return []
})
// A shared frame prevents the word from moving when seasons change.
const box = computed(() => props.isotype ? '-75 -5 435 430' : '-75 -5 1490 540')
const ratio = computed(() => props.isotype ? 435 / 430 : 1490 / 540)
const opacity = computed(() => Math.max(0, Math.min(1, props.accessoryOpacity)))
</script>

<template>
  <svg :width="height * ratio" :height="height" :viewBox="box" role="img" aria-label="Pisto">
    <title>Pisto</title>
    <path :d="isotype ? brandV3.p : brandV3.word" fill="currentColor" fill-rule="evenodd" />
    <g :transform="isotype ? undefined : 'translate(0 112)'" :opacity="opacity">
      <path v-for="layer in layers" :key="layer.name" :d="layer.d" :fill="layer.color" fill-rule="evenodd" />
    </g>
  </svg>
</template>
