import { onUnmounted, ref } from 'vue'

/**
 * Guardar varias cosas revisadas de una vez, una por una: lo guardado se queda aunque otra falle, y la que
 * falla se marca para reintentarla. `failure` dice cuántas no se pudieron.
 */
export function useApply<R extends { failed: boolean }>(
  save: (row: R, signal: AbortSignal) => Promise<void>,
  failure: (count: number) => string,
) {
  const applying = ref(false)
  const progress = ref({ done: 0, total: 0 })
  const error = ref('')
  /** Las guardadas desde que se abrió la hoja. */
  let applied = 0
  const abort = new AbortController()

  function reset() {
    applied = 0
    error.value = ''
  }
  /** Devuelve cuántas van guardadas; nada si alguna falló o se salió. */
  async function apply(rows: R[]): Promise<number | undefined> {
    if (applying.value) return undefined
    applying.value = true
    error.value = ''
    progress.value = { done: 0, total: rows.length }
    let failures = 0
    for (const row of rows) {
      try {
        await save(row, abort.signal)
        applied++
      } catch {
        if (abort.signal.aborted) return undefined
        failures++
        row.failed = true
      }
      progress.value.done++
    }
    applying.value = false
    if (!failures) return applied
    error.value = `${failure(failures)}. Revisa tu conexión y vuelve a aplicar.`
    return undefined
  }
  onUnmounted(() => abort.abort())
  return { applying, progress, error, reset, apply }
}
