<script setup lang="ts">
// Un renglón de un reparto: la ficha, el nombre y el importe, y debajo una barra del color de la ficha
// con su parte del total, el porcentaje y cuánto cambió.
defineProps<{
  name: string
  amount: string
  share: string
  /** De 0 a 1. */
  ratio: number
  color?: string | null
  change?: string
  /** Con qué se compara, al pasar por encima. */
  hint?: string
  /** El cambio que conviene ver: un gasto que subió o un ingreso que bajó. */
  strong?: boolean
  index: number
  opens?: boolean
}>()
defineEmits<{ open: [] }>()
</script>

<template>
  <li class="ranked" :style="{ '--i': Math.min(index, 8), '--dot': color || undefined }">
    <component
      :is="opens ? 'button' : 'div'"
      class="ranked-row"
      :type="opens ? 'button' : undefined"
      @click="opens && $emit('open')"
    >
      <slot />
      <span class="ranked-body">
        <span class="ranked-line">
          <span class="ranked-name">{{ name }}</span>
          <span class="ranked-amount tabular">{{ amount }}</span>
        </span>
        <span class="share-bar" aria-hidden="true"><i :style="{ '--share': ratio }" /></span>
        <span class="ranked-line is-small tabular">
          <span>{{ share }}</span>
          <span v-if="change" :class="{ 'is-strong': strong }" :title="hint">{{ change }}</span>
        </span>
      </span>
    </component>
  </li>
</template>
