import { defineStore } from 'pinia'
import { ref } from 'vue'

export interface Toast {
  id: number
  message: string
  tone: 'info' | 'error'
  actionLabel?: string
  onAction?: () => void
}

/**
 * Avisos breves en una región `aria-live`. Los errores no desaparecen solos (hay que
 * leerlos); los avisos con acción («Deshacer») duran lo suficiente para usarla.
 */
export const useToastStore = defineStore('toasts', () => {
  const toasts = ref<Toast[]>([])
  const timers = new Map<number, ReturnType<typeof setTimeout>>()
  let next = 1

  function dismiss(id: number) {
    clearTimeout(timers.get(id))
    timers.delete(id)
    toasts.value = toasts.value.filter((toast) => toast.id !== id)
  }

  function push(toast: Omit<Toast, 'id' | 'tone'> & { tone?: Toast['tone']; duration?: number }) {
    const { duration, tone = 'info', ...rest } = toast
    const id = next++
    toasts.value = [...toasts.value.slice(-2), { id, tone, ...rest }]
    const time = duration ?? (tone === 'error' ? 0 : rest.actionLabel ? 7000 : 4500)
    if (time > 0)
      timers.set(
        id,
        setTimeout(() => dismiss(id), time),
      )
    return id
  }

  const info = (message: string, extra: { actionLabel?: string; onAction?: () => void } = {}) =>
    push({ message, ...extra })
  const error = (message: string) => push({ message, tone: 'error' })

  return { toasts, push, info, error, dismiss }
})
