<script setup lang="ts">
import { computed, onUnmounted, ref } from 'vue'
import { FileUp, CheckCheck } from '@lucide/vue'
import { useWorkspace } from '../workspace'
import {
  previewBackup,
  confirmBackup,
  fileBase64,
  type BackupPreview,
  type ImportResult,
} from '../../../lib/imports'
import { formatMoney } from '../../../lib/money'
const workspace = useWorkspace()
const file = ref<File | null>(null),
  preview = ref<BackupPreview | null>(null),
  result = ref<ImportResult | null>(null)
const busy = ref(false),
  error = ref(''),
  accepted = ref(false),
  name = ref('Respaldo personal'),
  offset = ref('-06:00')
const abort = new AbortController()
const canWrite = computed(
  () => !!workspace.value && ['owner', 'admin', 'member'].includes(workspace.value.role),
)
function invalidate() {
  preview.value = null
  accepted.value = false
  error.value = ''
  result.value = null
}
function selectFile(event: Event) {
  invalidate()
  file.value = (event.target as HTMLInputElement).files?.[0] ?? null
}
async function inspect() {
  if (!file.value || !workspace.value || busy.value || !canWrite.value) return
  busy.value = true
  invalidate()
  try {
    preview.value = await previewBackup(
      workspace.value.id,
      await fileBase64(file.value),
      offset.value,
      abort.signal,
    )
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value = cause instanceof Error ? cause.message : 'No pudimos analizar el respaldo.'
  } finally {
    busy.value = false
  }
}
async function confirm() {
  if (!preview.value || !workspace.value || !accepted.value || busy.value || !canWrite.value) return
  if (
    !window.confirm(
      '¿Importar el respaldo en un espacio nuevo? Tus espacios actuales no se modificarán.',
    )
  )
    return
  busy.value = true
  error.value = ''
  try {
    result.value = await confirmBackup(
      workspace.value.id,
      preview.value.previewId,
      name.value.trim(),
      abort.signal,
    )
    file.value = null
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value =
        cause instanceof Error
          ? cause.message
          : 'No pudimos importar. Ningún cambio parcial se conserva.'
  } finally {
    busy.value = false
  }
}
onUnmounted(() => abort.abort())
</script>
<template>
  <section class="panel module-panel">
    <p class="eyebrow">Tus datos anteriores</p>
    <h1>Importar respaldo</h1>
    <p>
      Importa tu archivo de Money Manager en un espacio nuevo. Tus cuentas actuales no se mezclarán
      ni se modificarán.
    </p>
    <p v-if="!canWrite">Tu rol es de solo lectura. No puedes importar desde este espacio.</p>
    <form v-else-if="!result" class="account-form" @submit.prevent="inspect">
      <label
        >Respaldo personal<input
          type="file"
          accept=".mmbackup"
          :disabled="busy"
          @change="selectFile"
      /></label>
      <label
        >Zona de las fechas originales<select
          v-model="offset"
          :disabled="busy"
          @change="invalidate"
        >
          <option value="-06:00">Honduras (UTC−06:00)</option>
          <option value="+00:00">UTC</option>
        </select></label
      >
      <p class="form-hint">
        Máximo 8 MB. Al analizar, el archivo se envía a tu backend, se lee en modo solo lectura y el
        temporal se elimina. No se guarda en Git ni en Storage.
      </p>
      <button :disabled="busy || !file">
        <FileUp :size="18" aria-hidden="true" />{{ busy ? 'Procesando…' : 'Analizar sin importar' }}
      </button>
    </form>
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>
    <div v-if="result" role="status">
      <h2><CheckCheck :size="24" aria-hidden="true" /> Importación completada</h2>
      <p>
        {{ result.accounts }} cuentas, {{ result.categories }} categorías y
        {{ result.movements }} movimientos. Los saldos quedaron conciliados.
      </p>
      <a :href="`/dashboard?workspace=${encodeURIComponent(result.workspaceId)}`"
        >Abrir el espacio importado →</a
      >
    </div>
    <template v-else-if="preview">
      <h2>Vista previa — todavía no se ha importado</h2>
      <p>
        {{ preview.accounts.length }} cuentas · {{ preview.categories.length }} categorías ·
        {{ preview.movementCount }} movimientos. La vista previa caduca en 15 minutos.
      </p>
      <ul class="import-warnings">
        <li v-for="warning in preview.warnings" :key="warning">{{ warning }}</li>
      </ul>
      <p>
        Los ajustes iniciales representan la diferencia entre el saldo del respaldo y sus
        movimientos. Se registrarán como «Saldo inicial conciliado del respaldo» con fecha técnica
        01/01/1900, no como un ingreso o gasto.
      </p>
      <h3>Conciliación por cuenta</h3>
      <div class="import-table-wrapper">
        <table class="import-table">
          <thead>
            <tr>
              <th>Cuenta</th>
              <th>Ajuste inicial</th>
              <th>Saldo final esperado</th>
              <th>Estado</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="account in preview.accounts" :key="account.id">
              <td>
                {{ account.name
                }}<small v-if="!account.includeInTotal"> · Excluida del total</small>
              </td>
              <td>{{ formatMoney(account.openingMinor, account.currency) }}</td>
              <td>{{ formatMoney(account.expectedMinor, account.currency) }}</td>
              <td>{{ account.archived ? 'Archivada' : 'Activa' }}</td>
            </tr>
          </tbody>
        </table>
      </div>
      <h3>Ejemplos de movimientos</h3>
      <ul class="account-list">
        <li v-for="movement in preview.samples" :key="movement.id" class="movement-card">
          {{
            movement.kind === 'expense'
              ? 'Gasto'
              : movement.kind === 'income'
                ? 'Ingreso'
                : 'Transferencia'
          }}
          · {{ preview.accounts.find((a) => a.id === movement.accountId)?.name }} ·
          {{
            formatMoney(
              movement.amountMinor,
              preview.accounts.find((a) => a.id === movement.accountId)?.currency ?? 'HNL',
            )
          }}
          <p>
            {{
              new Date(movement.occurredAt).toLocaleDateString('es-HN', {
                timeZone: offset === '-06:00' ? 'America/Tegucigalpa' : 'UTC',
              })
            }}
            · {{ movement.note || 'Sin nota' }}
          </p>
        </li>
      </ul>
      <p v-if="preview.existingWorkspaceId" role="status">
        Este respaldo ya fue importado. Confirmar volverá al mismo espacio sin duplicar datos.
      </p>
      <form class="account-form" @submit.prevent="confirm">
        <label
          >Nombre del espacio nuevo<input v-model="name" maxlength="100" required :disabled="busy"
        /></label>
        <label class="checkbox-label"
          ><input v-model="accepted" type="checkbox" required :disabled="busy" />He revisado los
          importes, fechas, saldos y advertencias.</label
        >
        <button :disabled="busy || !accepted || !name.trim()">
          {{
            busy
              ? 'Importando…'
              : preview.existingWorkspaceId
                ? 'Abrir importación existente'
                : 'Confirmar importación'
          }}
        </button>
      </form>
    </template>
  </section>
</template>
