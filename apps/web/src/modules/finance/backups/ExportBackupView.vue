<script setup lang="ts">
import { onUnmounted, ref } from 'vue'
import { Download } from '@lucide/vue'
import { useWorkspace } from '../workspace'
import { exportBackup } from '../../../lib/imports'

const workspace = useWorkspace()
const busy = ref(false)
const error = ref('')
const done = ref(false)
const abort = new AbortController()
onUnmounted(() => abort.abort())

async function download() {
  if (!workspace.value || busy.value) return
  const space = workspace.value
  busy.value = true
  error.value = ''
  done.value = false
  try {
    const data = await exportBackup(space.id, abort.signal)
    if (abort.signal.aborted) return
    const url = URL.createObjectURL(new Blob([JSON.stringify(data)], { type: 'application/json' }))
    const link = document.createElement('a')
    link.href = url
    link.download = `pisto-${space.id}-${new Date().toISOString().slice(0, 10)}.pisto.json`
    document.body.appendChild(link)
    link.click()
    link.remove()
    setTimeout(() => URL.revokeObjectURL(url), 60_000)
    done.value = true
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value =
        cause instanceof Error
          ? cause.message
          : 'No pudimos exportar el respaldo. Intenta nuevamente.'
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <header class="page-head">
    <div>
      <h1>Exportar respaldo</h1>
      <p class="muted">Una copia de tu espacio, lista para guardar.</p>
    </div>
  </header>
  <div class="backup-export-panel">
    <span class="backup-scope"
      >Espacio: {{ workspace?.name }} · {{ workspace?.base_currency }}</span
    >
    <p>
      Descarga un archivo .pisto.json con las cuentas, categorías y movimientos, incluidos saldos
      iniciales, archivados y anulaciones.
    </p>
    <p>
      No incluye usuarios, contraseñas, permisos ni historial de ediciones. Puedes importarlo en un
      espacio independiente de Pisto; no es compatible con Money Manager.
    </p>
    <p>
      El archivo contiene datos financieros privados y no está cifrado. Guárdalo en un lugar seguro.
    </p>
    <button
      class="btn btn-primary"
      :disabled="busy || !workspace"
      :aria-busy="busy"
      @click="download"
    >
      <Download :size="18" aria-hidden="true" />
      {{ busy ? 'Preparando respaldo…' : 'Exportar y descargar archivo' }}
    </button>
    <p v-if="error" class="notice-error" role="alert">{{ error }}</p>
    <p v-if="done" role="status">Descarga iniciada. Revisa las descargas de tu navegador.</p>
  </div>
</template>
