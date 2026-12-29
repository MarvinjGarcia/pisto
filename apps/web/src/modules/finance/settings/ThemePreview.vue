<script setup lang="ts">
import type { PreviewColors } from '../../../assets/themes.generated'

// Pisto en miniatura con los colores de un tema: el saldo, un movimiento y la barra con el «+». Son
// formas, sin texto; el nombre va debajo.
defineProps<{ colors: PreviewColors }>()
</script>

<template>
  <span
    class="theme-preview"
    aria-hidden="true"
    :style="{
      '--p-bg': colors.bg,
      '--p-surface': colors.surface,
      '--p-line': colors.line,
      '--p-text': colors.text,
      '--p-muted': colors.textMuted,
      '--p-income': colors.income,
      '--p-action': colors.action,
      '--p-on-action': colors.onAction,
    }"
  >
    <i class="title" />
    <span class="panel">
      <i class="amount" />
      <i class="income" />
    </span>
    <span class="row"><i class="dot" /><i class="line" /></span>
    <span class="bar">
      <i class="tab" />
      <svg class="add" viewBox="0 0 12 12"><path d="M6 3.4v5.2M3.4 6h5.2" /></svg>
      <i class="tab" />
    </span>
  </span>
</template>

<style scoped>
.theme-preview {
  display: grid;
  gap: 8px;
  padding: 12px 10px 9px;
  border-radius: 16px;
  background: var(--p-bg);
  box-shadow: inset 0 0 0 1px var(--p-line);
}
i {
  display: block;
  height: 5px;
  border-radius: 3px;
}
.title {
  width: 45%;
  background: var(--p-text);
}
.panel {
  display: grid;
  gap: 6px;
  padding: 9px 8px;
  border-radius: 9px;
  background: var(--p-surface);
  box-shadow: 0 0 0 1px var(--p-line);
}
.amount {
  width: 78%;
  height: 7px;
  background: var(--p-text);
}
.income {
  width: 45%;
  background: var(--p-income);
}
.row {
  display: flex;
  align-items: center;
  gap: 6px;
}
.dot {
  width: 11px;
  height: 11px;
  border-radius: 50%;
  background: var(--p-line);
}
.line {
  width: 58%;
  background: var(--p-muted);
}
.bar {
  display: flex;
  align-items: center;
  justify-content: space-between;
  margin-top: 4px;
  padding: 3px 12px;
  border-radius: 11px;
  background: var(--p-surface);
  box-shadow: 0 0 0 1px var(--p-line);
}
.tab {
  background: var(--p-text);
  width: 6px;
  height: 6px;
  border-radius: 50%;
}
.add {
  width: 18px;
  height: 18px;
  border-radius: 6px;
  background: var(--p-action);
  stroke: var(--p-on-action);
  stroke-linecap: round;
  stroke-width: 1.3;
  fill: none;
}
</style>
