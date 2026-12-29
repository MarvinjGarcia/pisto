<script setup lang="ts">
import { computed, onUnmounted, ref } from 'vue'
import {
  Archive,
  Check,
  CircleCheck,
  ClockAlert,
  Download,
  FolderInput,
  Info,
  LockOpen,
  Minus,
  Sheet,
} from '@lucide/vue'
import ActionRow from '../../../components/ui/ActionRow.vue'
import RowFold from '../../../components/ui/RowFold.vue'
import { formatDay } from '../../../lib/format'
import { exportBackup, maxBackupBytes } from '../../../lib/imports'
import {
  backupIsOld,
  lastBackupText,
  readLastBackup,
  saveLastBackup,
} from '../../../lib/lastBackup'
import { isoDay, movementsSheet } from '../../../lib/movementsSheet'
import { useWorkspace } from '../workspace'

// Una sola pantalla: cuándo fue el último respaldo y guardar otro; al lado, la hoja de Excel y traer uno.
const workspace = useWorkspace()
const canWrite = computed(() => workspace.value?.role !== 'viewer')

type Kind = 'backup' | 'sheet'
const busy = ref<Kind>()
/** Lo que pasó con lo último que se pidió, junto a su botón. */
const outcome = ref<{ kind: Kind; text: string; failed?: boolean }>()
const last = ref(readLastBackup(workspace.value?.id ?? ''))
const old = computed(() => backupIsOld(last.value))
const status = computed(() =>
  last.value
    ? {
        title: `Tu último respaldo: ${lastBackupText(last.value)}`,
        detail: `Descargado desde este navegador el ${formatDay(last.value)}.`,
      }
    : {
        title: 'Aún no has guardado ninguno',
        detail: 'Un archivo con todo este espacio, para guardarlo donde quieras.',
      },
)

function download(name: string, content: string, type: string) {
  const link = document.createElement('a')
  link.href = URL.createObjectURL(new Blob([content], { type }))
  link.download = name
  document.body.append(link)
  link.click()
  link.remove()
  setTimeout(() => URL.revokeObjectURL(link.href), 60_000)
}
const abort = new AbortController()
onUnmounted(() => abort.abort())
async function save(kind: Kind) {
  const space = workspace.value
  if (!space || busy.value) return
  busy.value = kind
  outcome.value = undefined
  try {
    const data = await exportBackup(space.id, abort.signal)
    if (abort.signal.aborted) return
    if (data.format !== 'pisto' || data.version !== 1)
      throw new Error('El servidor no devolvió un respaldo válido.')
    const now = new Date()
    const stamp = `${isoDay(now)}-${now.toTimeString().slice(0, 5).replace(':', '')}`
    if (kind === 'sheet') {
      download(`pisto-movimientos-${stamp}.csv`, movementsSheet(data), 'text/csv')
    } else {
      const text = JSON.stringify(data)
      if (new Blob([text]).size > maxBackupBytes)
        throw new Error('El respaldo supera 8 MB y no se podría volver a traer. No se guardó.')
      download(`pisto-${stamp}.pisto.json`, text, 'application/json')
      saveLastBackup(space.id, now)
      last.value = now
    }
    outcome.value = {
      kind,
      text:
        kind === 'sheet'
          ? 'Está en tus descargas. Ábrelo con Excel o Google Sheets.'
          : 'Está en tus descargas. Consérvalo en un lugar privado.',
    }
  } catch (cause) {
    outcome.value = {
      kind,
      failed: true,
      text: cause instanceof Error ? cause.message : 'No pudimos preparar el archivo.',
    }
  } finally {
    busy.value = undefined
  }
}
</script>

<template>
  <section class="page">
    <header class="page-head">
      <div>
        <h1>Respaldos</h1>
        <p class="muted">Espacio {{ workspace?.name }}</p>
      </div>
    </header>

    <div class="pair-layout">
      <section class="card backup-card" aria-label="Guardar respaldo">
        <div class="backup-status" :class="{ 'is-old': old }">
          <component
            :is="!last ? Archive : old ? ClockAlert : CircleCheck"
            :size="28"
            aria-hidden="true"
          />
          <h2>{{ status.title }}</h2>
          <p class="muted">{{ status.detail }}</p>
        </div>
        <button
          type="button"
          class="btn btn-primary"
          :disabled="!!busy"
          :aria-busy="busy === 'backup'"
          @click="save('backup')"
        >
          <span v-if="busy === 'backup'" class="spinner" aria-hidden="true" />
          <Download v-else :size="18" aria-hidden="true" />
          {{ busy === 'backup' ? 'Preparando respaldo…' : 'Guardar respaldo' }}
        </button>
        <p
          v-if="outcome?.kind === 'backup'"
          :role="outcome.failed ? 'alert' : 'status'"
          :class="{ 'form-error': outcome.failed }"
        >
          {{ outcome.text }}
        </p>
        <p v-else class="backup-note">
          <LockOpen :size="15" aria-hidden="true" />
          No va cifrado. Guárdalo donde solo tú puedas abrirlo.
        </p>
      </section>

      <div class="row-card">
        <ActionRow
          :icon="Sheet"
          title="Exportar a Excel"
          :hint="busy === 'sheet' ? 'Preparando la hoja…' : 'Tus movimientos en una hoja (CSV).'"
          :busy="busy === 'sheet'"
          :disabled="!!busy"
          @click="save('sheet')"
        />
        <p
          v-if="outcome?.kind === 'sheet'"
          class="row-note"
          :role="outcome.failed ? 'alert' : 'status'"
          :class="{ 'form-error': outcome.failed }"
        >
          {{ outcome.text }}
        </p>
        <ActionRow
          v-if="canWrite"
          :icon="FolderInput"
          title="Traer un respaldo"
          hint="De Pisto o Money Manager, a un espacio nuevo."
          to="/dashboard/backups/import"
        />
        <RowFold :icon="Info" title="Qué lleva un respaldo">
          <ul class="facts">
            <li>
              <Check :size="16" aria-hidden="true" />
              Tus cuentas, categorías y movimientos, también los archivados y los anulados.
            </li>
            <li class="muted">
              <Minus :size="16" aria-hidden="true" />
              No lleva contraseñas, permisos ni el historial de ediciones.
            </li>
          </ul>
        </RowFold>
      </div>
    </div>
  </section>
</template>
