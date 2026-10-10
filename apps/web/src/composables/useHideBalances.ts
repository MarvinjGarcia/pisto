import { ref } from 'vue'

const key = 'pisto.hideBalances'
const read = () => {
  try {
    return localStorage.getItem(key) === '1'
  } catch {
    return false // El almacenamiento puede no estar disponible (navegación privada).
  }
}
const hidden = ref(read())

/** «Ocultar saldos»: una preferencia de este navegador, no financiera (se recuerda entre visitas). */
export function useHideBalances() {
  function toggle() {
    hidden.value = !hidden.value
    try {
      localStorage.setItem(key, hidden.value ? '1' : '0')
    } catch {
      /* Se conserva en memoria. */
    }
  }
  return { hidden, toggle }
}
