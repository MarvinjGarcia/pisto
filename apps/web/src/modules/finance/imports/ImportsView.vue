<script setup lang="ts">
import { computed, onUnmounted, ref, inject } from 'vue'
import { workspaceManagerKey } from '../workspaces/manager'
import { useRouter } from 'vue-router'
import { useToastStore } from '../../../stores/toasts'
import { CheckCheck, FileText, TriangleAlert, Upload, X } from '@lucide/vue'
import {
  previewBackup,
  confirmBackup,
  fileBase64,
  type BackupPreview,
  type ImportResult,
} from '../../../lib/imports'
import { formatAmount } from '../../../lib/money'
import { useConfirm } from '../../../stores/confirm'
import SegmentedControl from '../../../components/ui/SegmentedControl.vue'
import { useWorkspace } from '../workspace'

const workspace = useWorkspace()
const spaces = inject(workspaceManagerKey, null)
const router = useRouter(),
  toasts = useToastStore()
const confirm = useConfirm()
const abort = new AbortController()

const maxBytes = 8 * 1024 * 1024
const zones = [
  { value: '-06:00', label: 'Honduras (UTC−06:00)' },
  { value: '+00:00', label: 'UTC' },
] as const

const file = ref<File | null>(null)
const preview = ref<BackupPreview | null>(null)
const result = ref<ImportResult | null>(null)
const busy = ref(false)
const error = ref('')
const accepted = ref(false)
const name = ref('Respaldo personal')
const offset = ref<(typeof zones)[number]['value']>('-06:00')
const dragging = ref(false)
const picker = ref<HTMLInputElement | null>(null)

const canWrite = computed(
  () => !!workspace.value && ['owner', 'admin', 'member'].includes(workspace.value.role),
)
const sizeLabel = computed(() => {
  const bytes = file.value?.size ?? 0
  return bytes >= 1024 * 1024
    ? `${(bytes / (1024 * 1024)).toFixed(1)} MB`
    : `${Math.max(1, Math.round(bytes / 1024))} KB`
})
const accountOf = (id: string) => preview.value?.accounts.find((a) => a.id === id)
const kindLabel = {
  expense: 'Gasto',
  income: 'Ingreso',
  transfer: 'Transferencia',
  opening_balance: 'Saldo inicial',
} as const

function invalidate() {
  preview.value = null
  accepted.value = false
  error.value = ''
  result.value = null
}
function take(next: File | null) {
  invalidate()
  if (next && (!/\.(mmbackup|pisto\.json)$/i.test(next.name) || next.size > maxBytes)) {
    file.value = null
    error.value = 'Selecciona un archivo .mmbackup o .pisto.json de hasta 8 MB.'
    return
  }
  file.value = next
}
function onPick(event: Event) {
  take((event.target as HTMLInputElement).files?.[0] ?? null)
}
function onDrop(event: DragEvent) {
  dragging.value = false
  if (busy.value || !canWrite.value) return
  take(event.dataTransfer?.files?.[0] ?? null)
}
function removeFile() {
  take(null)
  if (picker.value) picker.value.value = ''
}

async function inspect() {
  if (!file.value || !workspace.value || busy.value || !canWrite.value) return
  busy.value = true
  invalidate()
  try {
    preview.value = await previewBackup(
      workspace.value.id,
      await fileBase64(file.value),
      file.value.name.toLowerCase().endsWith('.pisto.json') ? '+00:00' : offset.value,
      abort.signal,
    )
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value = cause instanceof Error ? cause.message : 'No pudimos revisar el respaldo.'
  } finally {
    busy.value = false
  }
}

async function importNow() {
  if (!preview.value || !workspace.value || !accepted.value || busy.value || !canWrite.value) return
  const ok = await confirm({
    title: '¿Importar el respaldo?',
    message: 'Se creará un espacio nuevo. Tus espacios actuales no se modificarán.',
    confirmLabel: 'Importar',
  })
  if (!ok) return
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
    if (spaces) {
      const restoredId = result.value.workspaceId
      await spaces.refresh(restoredId)
      await router.push({ path: '/dashboard', query: { workspace: restoredId } })
      toasts.info('Respaldo importado. Ya puedes usar su espacio.')
    }
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value =
        cause instanceof Error
          ? cause.message
          : 'No pudimos importar. No se conservó ningún cambio parcial.'
  } finally {
    busy.value = false
  }
}
onUnmounted(() => abort.abort())
</script>

<template>
  <section class="page import-page">
    <header class="page-head">
      <div>
        <h1>Importar respaldo</h1>
        <p class="muted">
          Restaura un .pisto.json de Pisto o un .mmbackup de tu app anterior en un espacio nuevo.
          Tus cuentas actuales no se mezclan ni se modifican.
        </p>
      </div>
    </header>

    <p v-if="!canWrite" class="notice">
      Tu rol es de solo lectura: no puedes importar desde este espacio.
    </p>

    <!-- 1 · Elegir el archivo -->
    <form v-else-if="!result && !preview" class="import-card" @submit.prevent="inspect">
      <div
        class="dropzone"
        :class="{ 'is-over': dragging, 'has-file': !!file }"
        @dragover.prevent="dragging = !busy"
        @dragleave="dragging = false"
        @drop.prevent="onDrop"
      >
        <template v-if="!file">
          <Upload :size="28" aria-hidden="true" />
          <p><strong>Arrastra aquí tu archivo</strong></p>
          <p class="muted small">o elígelo desde tu equipo · .mmbackup o .pisto.json, hasta 8 MB</p>
          <label class="btn btn-outline" :class="{ 'is-disabled': busy }">
            Elegir archivo
            <input
              ref="picker"
              type="file"
              accept=".mmbackup,.pisto.json,.json"
              class="visually-hidden"
              :disabled="busy"
              @change="onPick"
            />
          </label>
        </template>
        <div v-else class="file-card">
          <FileText :size="28" aria-hidden="true" />
          <span class="movement-text">
            <span class="movement-title">{{ file.name }}</span>
            <span class="movement-sub">{{ sizeLabel }}</span>
          </span>
          <button
            type="button"
            class="icon-button"
            aria-label="Quitar el archivo"
            :disabled="busy"
            @click="removeFile"
          >
            <X :size="18" aria-hidden="true" />
          </button>
        </div>
      </div>

      <div v-if="!file?.name.toLowerCase().endsWith('.pisto.json')" class="field">
        <span class="group-label">Zona de las fechas originales</span>
        <SegmentedControl
          v-model="offset"
          :options="zones"
          label="Zona de las fechas originales"
          name="import-zone"
          :disabled="busy"
          @update:model-value="invalidate"
        />
      </div>
      <p v-else class="muted small">
        Pisto conserva las fechas exactas; no necesita ajuste de zona horaria.
      </p>
      <p class="muted small">
        Primero se revisa el archivo: no se importa nada hasta que lo confirmes. El archivo se usa
        solo para esta revisión y no se guarda.
      </p>

      <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      <div class="form-actions">
        <button type="submit" class="btn btn-primary" :disabled="busy || !file" :aria-busy="busy">
          {{ busy ? 'Revisando…' : 'Revisar archivo' }}
        </button>
      </div>
    </form>

    <!-- 3 · Hecho -->
    <section v-if="result" class="import-card import-done" role="status">
      <CheckCheck :size="32" aria-hidden="true" />
      <h2>Importación completada</h2>
      <p class="muted">
        {{ result.accounts }} cuentas, {{ result.categories }} categorías y
        {{ result.movements }} movimientos. Los saldos quedaron conciliados.
      </p>
      <a
        class="btn btn-primary"
        :href="`/dashboard?workspace=${encodeURIComponent(result.workspaceId)}`"
        >Abrir el espacio importado →</a
      >
    </section>

    <!-- 2 · Revisar y confirmar -->
    <template v-else-if="preview">
      <section class="import-card">
        <h2>Revisa antes de importar</h2>
        <p class="muted">Todavía no se ha importado nada. Esta revisión caduca en 15 minutos.</p>
        <div class="trio" aria-label="Contenido del respaldo">
          <div>
            <span class="muted">Cuentas</span><strong>{{ preview.accounts.length }}</strong>
          </div>
          <div>
            <span class="muted">Categorías</span><strong>{{ preview.categories.length }}</strong>
          </div>
          <div>
            <span class="muted">Movimientos</span><strong>{{ preview.movementCount }}</strong>
          </div>
        </div>
        <div v-if="preview.warnings.length" class="notice">
          <TriangleAlert :size="18" aria-hidden="true" />
          <ul>
            <li v-for="warning in preview.warnings" :key="warning">{{ warning }}</li>
          </ul>
        </div>
        <p v-if="preview.existingWorkspaceId" class="notice" role="status">
          Este respaldo ya se importó. Confirmar te lleva al mismo espacio, sin duplicar datos.
        </p>
      </section>

      <section class="import-card">
        <h2>Cuentas y saldos</h2>
        <p class="muted small">
          Cada saldo inicial se ajusta para que, junto con los movimientos del respaldo, coincida
          con el saldo que tenías. Se guarda como «Saldo inicial conciliado del respaldo», con fecha
          01/01/1900: no cuenta como ingreso ni gasto.
        </p>
        <ul class="import-accounts">
          <li v-for="account in preview.accounts" :key="account.id">
            <span class="movement-text">
              <span class="movement-title">{{ account.name }}</span>
              <span class="movement-sub">
                {{
                  [
                    account.archived ? 'Archivada' : null,
                    account.includeInTotal ? null : 'Fuera del total',
                  ]
                    .filter(Boolean)
                    .join(' · ') || 'Activa'
                }}
              </span>
            </span>
            <span class="import-figures tabular">
              <span>{{ formatAmount(account.expectedMinor, account.currency) }}</span>
              <small class="muted"
                >Ajuste inicial {{ formatAmount(account.openingMinor, account.currency) }}</small
              >
            </span>
          </li>
        </ul>
      </section>

      <section v-if="preview.samples.length" class="import-card">
        <h2>Ejemplos de movimientos</h2>
        <ul class="import-accounts">
          <li v-for="movement in preview.samples" :key="movement.id">
            <span class="movement-text">
              <span class="movement-title">{{ movement.note || 'Sin nota' }}</span>
              <span class="movement-sub">
                {{ kindLabel[movement.kind] }} · {{ accountOf(movement.accountId)?.name }} ·
                {{
                  new Date(movement.occurredAt).toLocaleDateString('es-HN', {
                    timeZone: offset === '-06:00' ? 'America/Tegucigalpa' : 'UTC',
                  })
                }}
              </span>
            </span>
            <span class="import-figures tabular">{{
              formatAmount(movement.amountMinor, accountOf(movement.accountId)?.currency ?? 'HNL')
            }}</span>
          </li>
        </ul>
      </section>

      <form class="import-card" @submit.prevent="importNow">
        <label class="field">
          <span>Nombre del espacio nuevo</span>
          <input v-model="name" maxlength="100" required :disabled="busy" />
        </label>
        <label class="check-field">
          <input v-model="accepted" type="checkbox" :disabled="busy" />
          He revisado los importes, las fechas, los saldos y las advertencias.
        </label>
        <p v-if="error" class="form-error" role="alert">{{ error }}</p>
        <div class="form-actions">
          <button
            type="submit"
            class="btn btn-primary"
            :disabled="busy || !accepted || !name.trim()"
          >
            {{
              busy
                ? 'Importando…'
                : preview.existingWorkspaceId
                  ? 'Abrir la importación existente'
                  : 'Importar'
            }}
          </button>
          <button type="button" class="btn btn-ghost" :disabled="busy" @click="removeFile">
            Elegir otro archivo
          </button>
        </div>
      </form>
    </template>
  </section>
</template>
