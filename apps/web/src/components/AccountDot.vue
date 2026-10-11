<script setup lang="ts">
import { computed } from 'vue'
import { accountKindStyle } from '../lib/accountStyle'

// El círculo de una cuenta: el icono y el color de su tipo, con el mismo aspecto que el de las
// categorías.
const props = withDefaults(defineProps<{ kind?: string | null; size?: number }>(), {
  kind: null,
  size: 40,
})
const style = computed(() => accountKindStyle(props.kind))
</script>

<template>
  <span
    class="category-dot"
    :style="{ '--dot': style.color, width: `${size}px`, height: `${size}px` }"
    aria-hidden="true"
  >
    <component :is="style.icon" :size="Math.round(size * 0.5)" />
  </span>
</template>
