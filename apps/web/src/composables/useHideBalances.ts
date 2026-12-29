import { ref } from 'vue'

/** Una preferencia de este navegador, no financiera: se recuerda entre visitas. */
function remembered(key: string) {
  const read = () => {
    try {
      return localStorage.getItem(key) === '1'
    } catch {
      return false // El almacenamiento puede no estar disponible (navegación privada).
    }
  }
  const value = ref(read())
  function toggle() {
    value.value = !value.value
    try {
      localStorage.setItem(key, value.value ? '1' : '0')
    } catch {
      /* Se conserva en memoria. */
    }
  }
  return { value, toggle }
}
const balances = remembered('pisto.hideBalances')
const amounts = remembered('pisto.hideAmounts')

/**
 * Qué se tapa cuando la pantalla se va a ver de lado. Son dos preferencias, como en la app:
 * - `hidden`, el ojo de la Billetera: saldos, totales y cifras de Estadísticas.
 * - `amountsHidden`: el importe de cada movimiento. Va aparte porque sin importes la lista pierde casi
 *   todo su uso; se cambia en Configuración.
 */
export function useHideBalances() {
  return {
    hidden: balances.value,
    toggle: balances.toggle,
    amountsHidden: amounts.value,
    toggleAmounts: amounts.toggle,
  }
}
