import { defineStore } from 'pinia'
import { ref } from 'vue'

export interface ConfirmOptions {
  title: string
  message: string
  confirmLabel?: string
  cancelLabel?: string
  /** `danger` pinta la acción como destructiva (anular, archivar). */
  tone?: 'default' | 'danger'
}

/**
 * Confirmaciones propias en lugar de `window.confirm`: con contexto visual, accesibles y
 * con el foco devuelto al cerrar. `ask()` devuelve una promesa con la respuesta.
 */
export const useConfirmStore = defineStore('confirm', () => {
  const state = ref<Required<ConfirmOptions> | null>(null)
  let resolver: ((value: boolean) => void) | null = null

  function ask(options: ConfirmOptions) {
    resolver?.(false)
    return new Promise<boolean>((resolve) => {
      resolver = resolve
      state.value = {
        confirmLabel: 'Aceptar',
        cancelLabel: 'Volver',
        tone: 'default',
        ...options,
      }
    })
  }
  function answer(value: boolean) {
    resolver?.(value)
    resolver = null
    state.value = null
  }
  return { state, ask, answer }
})

/** Atajo para los componentes: `const confirm = useConfirm(); if (await confirm({...})) …`. */
export function useConfirm() {
  return useConfirmStore().ask
}
