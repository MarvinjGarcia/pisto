<script lang="ts">
export type GlyphName = 'wallet' | 'movements' | 'statistics' | 'more'

// Los mismos dibujos que la barra de la app (apps/mobile/lib/core/widgets/pisto_nav_bar.dart), sobre
// una cuadrícula de 24: en línea cuando la sección está apagada y rellenos en la que se ve.
const box = (x: number, y: number, w: number, h: number, r: number) =>
  `M${x + r} ${y}h${w - 2 * r}a${r} ${r} 0 0 1 ${r} ${r}v${h - 2 * r}a${r} ${r} 0 0 1-${r} ${r}h-${w - 2 * r}a${r} ${r} 0 0 1-${r}-${r}v-${h - 2 * r}a${r} ${r} 0 0 1 ${r}-${r}z`
const dot = (x: number, y: number, r: number) => box(x - r, y - r, 2 * r, 2 * r, r)
/** Un recibo: esquinas suaves arriba y, abajo, el corte en zigzag. */
function receipt(
  left: number,
  top: number,
  right: number,
  bottom: number,
  r: number,
  bite: number,
) {
  const cuts = [1, 2, 3, 4, 5, 6].map(
    (i) => `L${right - ((right - left) / 6) * i} ${i % 2 ? bottom - bite : bottom}`,
  )
  return `M${left + r} ${top}H${right - r}A${r} ${r} 0 0 1 ${right} ${top + r}V${bottom}${cuts.join('')}V${top + r}A${r} ${r} 0 0 1 ${left + r} ${top}z`
}
const grid = (at: readonly number[], size: number, r: number) =>
  at.flatMap((x) => at.map((y) => box(x, y, size, size, r))).join('')

/** `clasp` es el broche de la billetera, que va relleno también en el dibujo en línea. */
const glyphs: Record<GlyphName, { line: string; solid: string; clasp?: string }> = {
  wallet: {
    line: `M5.6 5.5A1.7 1.7 0 0 1 7.3 3.9H16.7A1.7 1.7 0 0 1 18.4 5.5${box(3.2, 8.6, 17.6, 11.5, 2.7)}`,
    clasp: dot(16.8, 14.35, 1.45),
    solid: `M4.6 6.3V5.4A2.4 2.4 0 0 1 7 3H17A2.4 2.4 0 0 1 19.4 5.4V6.3z${box(2.4, 7.9, 19.2, 13.1, 3.4)}${dot(17, 14.45, 1.75)}`,
  },
  movements: {
    line: `${receipt(6, 2.95, 18, 20.4, 1.1, 1.45)}M9.2 7.5H14.8M9.2 11.5H14.8`,
    solid:
      receipt(5, 2, 19, 22, 1.6, 1.75) +
      box(8.05, 6.4, 7.9, 1.7, 0.85) +
      box(8.05, 10.2, 7.9, 1.7, 0.85) +
      box(8.05, 14, 5.1, 1.7, 0.85),
  },
  statistics: {
    line:
      box(3.95, 12.9, 3, 7.2, 1.1) + box(10.5, 4.4, 3, 15.7, 1.1) + box(17.05, 9.4, 3, 10.7, 1.1),
    solid: box(3, 12, 4.8, 9, 1.7) + box(9.6, 3.5, 4.8, 17.5, 1.7) + box(16.2, 8.5, 4.8, 12.5, 1.7),
  },
  more: { line: grid([3.95, 14.15], 5.9, 1.6), solid: grid([3, 13.2], 7.8, 2.4) },
}
</script>

<script setup lang="ts">
withDefaults(defineProps<{ name: GlyphName; size?: number }>(), { size: 24 })
</script>

<template>
  <svg class="nav-glyph" viewBox="0 0 24 24" :width="size" :height="size" aria-hidden="true">
    <g class="glyph-line">
      <path
        :d="glyphs[name].line"
        fill="none"
        stroke="currentColor"
        stroke-width="1.9"
        stroke-linecap="round"
        stroke-linejoin="round"
      />
      <path v-if="glyphs[name].clasp" :d="glyphs[name].clasp" fill="currentColor" />
    </g>
    <path class="glyph-solid" :d="glyphs[name].solid" fill="currentColor" fill-rule="evenodd" />
  </svg>
</template>
