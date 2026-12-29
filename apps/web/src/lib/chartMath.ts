// Cálculos y textos de las gráficas. Los importes siguen en `bigint`; solo las coordenadas de
// dibujo pasan a `number`. Son los mismos que usa la app móvil (`chart_format.dart`).

/** Importe en unidades mayores para dibujar (nunca para mostrar ni sumar). */
export const drawValue = (minor: bigint): number => Number(minor) / 100

/** Porcentaje con un decimal exacto («12.3 %») con aritmética entera. */
export function formatPercent(part: bigint, whole: bigint): string {
  if (whole <= 0n) return '0.0 %'
  const tenths = Number((part * 2000n + whole) / (whole * 2n))
  return `${Math.trunc(tenths / 10)}.${tenths % 10} %`
}

/**
 * El porcentaje entero de cada importe, repartido para que juntos sumen 100: lo que falta por
 * redondear va a los que más cerca estaban del siguiente.
 */
export function wholePercents(amounts: bigint[]): number[] {
  const total = amounts.reduce((sum, amount) => sum + amount, 0n)
  if (total <= 0n) return amounts.map(() => 0)
  const shares = amounts.map((amount) => Number((amount * 100n) / total))
  const left = 100 - shares.reduce((sum, share) => sum + share, 0)
  const rest = (i: number) => (amounts[i]! * 100n) % total
  const order = amounts.map((_, i) => i)
  order.sort((a, b) => (rest(a) === rest(b) ? a - b : rest(a) < rest(b) ? 1 : -1))
  for (const i of order.slice(0, left)) shares[i]!++
  return shares
}
/** «39 %»; lo que no llega a uno, «<1 %». */
export const formatShare = (percent: number, amount: bigint) =>
  percent === 0 && amount > 0n ? '<1 %' : `${percent} %`

/** Proporción gráfica (0–1) de un importe respecto al máximo, con aritmética entera. */
export function chartRatio(amount: bigint, maximum: bigint): number {
  if (maximum <= 0n) return 0
  const scaled = (amount * 10000n) / maximum
  if (scaled < 0n) return 0
  if (scaled > 10000n) return 1
  return Number(scaled) / 10000
}
