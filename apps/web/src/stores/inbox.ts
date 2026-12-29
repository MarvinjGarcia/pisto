import { defineStore } from 'pinia'
import { computed, shallowRef } from 'vue'
import { listPending, type PendingMovement } from '../lib/inbox'

/** Pasado este rato, al volver a la pestaña se pregunta otra vez si llegó algo. */
const freshFor = 60_000

/**
 * Los avisos del banco por confirmar del espacio activo. Los comparten la pantalla, el menú y la
 * Billetera: al confirmar uno, el número baja en todas partes sin volver a pedirlo.
 */
export const useInboxStore = defineStore('inbox', () => {
  const items = shallowRef<PendingMovement[] | null>(null)
  const count = computed(() => items.value?.length ?? 0)
  let workspace = ''
  let askedAt = 0
  let running: Promise<void> | null = null
  /** Sube con cada cambio propio: una respuesta pedida antes de él ya no vale. */
  let version = 0
  function changed() {
    version++
    running = null
  }

  /** Sin espacio (o sin permiso para confirmar en él), no hay avisos. */
  function refresh(ws: string): Promise<void> {
    if (ws !== workspace) {
      changed()
      workspace = ws
      items.value = null
    }
    if (!ws) return Promise.resolve()
    if (running) return running
    const asked = version
    askedAt = Date.now()
    const request = listPending(ws)
      .then((list) => {
        if (asked === version) items.value = list
      })
      .finally(() => {
        if (asked === version) running = null
      })
    running = request
    return request
  }
  const refreshIfOld = async () => {
    if (workspace && Date.now() - askedAt > freshFor) await refresh(workspace)
  }

  function remove(id: string) {
    changed()
    items.value = (items.value ?? []).filter((item) => item.id !== id)
  }
  /** Devuelve uno a su sitio, si aún se está en su espacio. */
  function putBack(ws: string, item: PendingMovement, index: number) {
    if (ws !== workspace) return
    changed()
    const list = (items.value ?? []).filter((other) => other.id !== item.id)
    list.splice(index, 0, item)
    items.value = list
  }

  return { items, count, refresh, refreshIfOld, remove, putBack }
})
