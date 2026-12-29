import { onBeforeUnmount, onMounted, ref } from 'vue'

/**
 * Cuánto tapa el teclado del teléfono por abajo, en píxeles. Los navegadores no encogen la página al
 * abrirlo: una hoja pegada al borde quedaría con sus botones debajo.
 */
export function useKeyboardInset() {
  const inset = ref(0)
  const viewport = typeof window === 'undefined' ? null : window.visualViewport
  const read = () => {
    if (!viewport || viewport.scale > 1.01) return // Con la página ampliada no es el teclado.
    const covered = window.innerHeight - viewport.height - viewport.offsetTop
    inset.value = covered > 80 ? Math.round(covered) : 0
  }
  onMounted(() => {
    viewport?.addEventListener('resize', read)
    viewport?.addEventListener('scroll', read)
  })
  onBeforeUnmount(() => {
    viewport?.removeEventListener('resize', read)
    viewport?.removeEventListener('scroll', read)
  })
  return inset
}
