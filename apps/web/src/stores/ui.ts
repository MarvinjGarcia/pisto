import { defineStore } from 'pinia'
import { ref } from 'vue'
import type { Movement } from '../lib/transactions'

const sidebarKey = 'pisto.sidebar'
const readSidebar = () => {
  try {
    return localStorage.getItem(sidebarKey) === 'collapsed'
  } catch {
    return false // El almacenamiento puede no estar disponible (navegación privada).
  }
}

/**
 * Estado de la interfaz que comparten el lateral, la barra superior y los módulos:
 * lateral plegado, paleta de comandos, panel de registro de movimientos y un contador
 * que avisa a las pantallas de que los datos pudieron cambiar (como `onDataChanged` en
 * la app móvil).
 */
export const useUiStore = defineStore('ui', () => {
  const sidebarCollapsed = ref(readSidebar())
  const paletteOpen = ref(false)
  const moreOpen = ref(false)
  const sheetOpen = ref(false)
  const sheetMovement = ref<Movement | null>(null)
  const dataVersion = ref(0)
  const profileVersion = ref(0)

  function toggleSidebar() {
    sidebarCollapsed.value = !sidebarCollapsed.value
    try {
      localStorage.setItem(sidebarKey, sidebarCollapsed.value ? 'collapsed' : 'expanded')
    } catch {
      /* Se conserva en memoria. */
    }
  }

  /** Abre el panel de registro: sin argumento crea un movimiento; con uno, lo corrige. */
  function openMovementSheet(movement: Movement | null = null) {
    sheetMovement.value = movement
    sheetOpen.value = true
  }
  function closeMovementSheet() {
    sheetOpen.value = false
  }

  /** Algo cambió (se guardó, anuló o restauró un movimiento): las pantallas se refrescan. */
  function notifyChanged() {
    dataVersion.value++
  }

  /** Cambió el perfil (nombre visible): el menú de cuenta y el saludo lo vuelven a leer. */
  function notifyProfileChanged() {
    profileVersion.value++
  }

  return {
    sidebarCollapsed,
    paletteOpen,
    moreOpen,
    sheetOpen,
    sheetMovement,
    dataVersion,
    profileVersion,
    toggleSidebar,
    openMovementSheet,
    closeMovementSheet,
    notifyChanged,
    notifyProfileChanged,
  }
})
