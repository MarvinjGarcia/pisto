<script setup lang="ts">
import { computed } from 'vue'
import { accountDisplayColor, accountDisplayIcon } from '../lib/accountStyle'

// El círculo de una cuenta: el icono y el color de su tipo, con el mismo aspecto que el de las
// categorías.
const props = withDefaults(
  defineProps<{
    kind?: string | null
    icon?: string | null
    color?: string | null
    size?: number
  }>(),
  { kind: null, icon: null, color: null, size: 40 },
)
const color = computed(() => accountDisplayColor(props.kind, props.color))
const icon = computed(() => accountDisplayIcon(props.kind, props.icon))
</script>

<template>
  <span
    class="category-dot"
    :style="{ '--dot': color, width: `${size}px`, height: `${size}px` }"
    aria-hidden="true"
  >
    <component :is="icon" :size="Math.round(size * 0.5)" />
  </span>
</template>
