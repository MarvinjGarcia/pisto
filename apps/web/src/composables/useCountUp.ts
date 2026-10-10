import { onBeforeUnmount, ref, watch, type Ref } from 'vue'

/** La fracción `t` (0–1) de `value`, exacta en los extremos y con aritmética entera. */
export function fraction(value: bigint, t: number): bigint {
  if (t >= 1) return value
  if (t <= 0) return 0n
  return (value * BigInt(Math.round(t * 1000))) / 1000n
}

export const prefersReducedMotion = () =>
  typeof window !== 'undefined' && !!window.matchMedia?.('(prefers-reduced-motion: reduce)').matches

/**
 * Un importe que «cuenta» desde cero hasta `target` al aparecer o al cambiar `restart`.
 * Es solo visual: en cada cuadro se enseña una fracción exacta (`bigint`) y el último cuadro es
 * exactamente `target`. Sin animación si `enabled` es falso, el valor es cero o la persona pidió
 * reducir el movimiento. Quien lo muestre debe dejar el valor final en su etiqueta accesible.
 */
export function useCountUp(
  target: Ref<bigint>,
  options: { enabled?: Ref<boolean>; restart?: Ref<unknown>; duration?: number } = {},
) {
  const shown = ref(target.value)
  let frame = 0
  const duration = options.duration ?? 800

  function stop() {
    if (frame) cancelAnimationFrame(frame)
    frame = 0
  }
  function run() {
    stop()
    const animate =
      (options.enabled?.value ?? true) &&
      target.value !== 0n &&
      !prefersReducedMotion() &&
      typeof requestAnimationFrame !== 'undefined'
    if (!animate) {
      shown.value = target.value
      return
    }
    const start = performance.now()
    shown.value = 0n
    const step = (now: number) => {
      const t = Math.min(1, (now - start) / duration)
      // easeOutCubic
      shown.value = fraction(target.value, 1 - (1 - t) ** 3)
      frame = t < 1 ? requestAnimationFrame(step) : 0
    }
    frame = requestAnimationFrame(step)
  }

  // Un cambio de valor sin reinicio (p. ej. tras guardar) actualiza el número sin contar de nuevo.
  watch(target, (value) => {
    if (!frame) shown.value = value
  })
  watch(() => [options.restart?.value, options.enabled?.value], run, { immediate: true })
  onBeforeUnmount(stop)
  return shown
}
