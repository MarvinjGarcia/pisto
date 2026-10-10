// Cálculos y textos de las gráficas. Los importes siguen en `bigint`; solo las coordenadas de
// dibujo pasan a `number`. Son los mismos que usa la app móvil (`chart_format.dart`).

/** Importe en unidades mayores para dibujar (nunca para mostrar ni sumar). */
export const drawValue = (minor: bigint): number => Number(minor) / 100

/** Texto corto para ejes: «950», «1.5 mil», «12 mil», «1.2 M». */
export function compactAmount(units: number): string {
  const sign = units < 0 ? '−' : ''
  const value = Math.abs(units)
  const trim = (v: number) => v.toFixed(1).replace(/\.0$/, '')
  if (value >= 1e6) return `${sign}${trim(value / 1e6)} M`
  if (value >= 1e4) return `${sign}${Math.round(value / 1e3)} mil`
  if (value >= 1e3) return `${sign}${trim(value / 1e3)} mil`
  return `${sign}${Math.round(value)}`
}

/** Porcentaje con un decimal exacto («12.3 %») con aritmética entera. */
export function formatPercent(part: bigint, whole: bigint): string {
  if (whole <= 0n) return '0.0 %'
  const tenths = Number((part * 2000n + whole) / (whole * 2n))
  return `${Math.trunc(tenths / 10)}.${tenths % 10} %`
}

/**
 * Variación porcentual entre dos importes no negativos, con un decimal. Es `null` cuando no hay
 * base de comparación (el periodo anterior fue cero).
 */
export function variationPercent(current: bigint, previous: bigint): number | null {
  if (previous <= 0n) return null
  const diff = current - previous
  const tenths = Number((diff * 2000n + (diff < 0n ? -previous : previous)) / (previous * 2n))
  return tenths / 10
}

/** «12.3 %» sin signo (el sentido lo dan la flecha y el texto). */
export const formatVariation = (percent: number) => `${Math.abs(percent).toFixed(1)} %`

/**
 * Eje «agradable»: un paso redondo (1, 2 o 5 por una potencia de diez) y el máximo que cubre
 * `max`, para que los rótulos sean 0, 2 mil, 4 mil…
 */
export function niceAxis(max: number, ticks = 3): { interval: number; top: number } {
  if (max <= 0) return { interval: 1, top: 1 }
  const raw = max / ticks
  let magnitude = 1
  while (magnitude * 10 <= raw) magnitude *= 10
  while (magnitude > raw) magnitude /= 10
  const scaled = raw / magnitude
  const step = scaled <= 1 ? 1 : scaled <= 2 ? 2 : scaled <= 5 ? 5 : 10
  const interval = step * magnitude
  let top = Math.ceil(max / interval) * interval
  if (top <= max) top += interval
  return { interval, top }
}

/** Proporción gráfica (0–1) de un importe respecto al máximo, con aritmética entera. */
export function chartRatio(amount: bigint, maximum: bigint): number {
  if (maximum <= 0n) return 0
  const scaled = (amount * 10000n) / maximum
  if (scaled < 0n) return 0
  if (scaled > 10000n) return 1
  return Number(scaled) / 10000
}
