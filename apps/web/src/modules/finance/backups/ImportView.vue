<script setup lang="ts">
import { computed, onUnmounted, ref, shallowRef } from 'vue'
import { onBeforeRouteLeave, useRouter } from 'vue-router'
import {
  ArrowLeft,
  CircleCheck,
  Eye,
  FileText,
  Layers,
  List,
  Shapes,
  TriangleAlert,
  Upload,
} from '@lucide/vue'
import RowFold from '../../../components/ui/RowFold.vue'
import SegmentedControl from '../../../components/ui/SegmentedControl.vue'
import { useHideBalances } from '../../../composables/useHideBalances'
import { wasRejected } from '../../../lib/api'
import { formatDateTime } from '../../../lib/format'
import {
  importBackup,
  isBackup,
  isNative,
  reviewBackup,
  spaceNameIn,
  type BackupMovement,
  type BackupPreview,
} from '../../../lib/imports'
import { formatAmount } from '../../../lib/money'
import { movementKinds } from '../../../lib/transactions'
import { useToastStore } from '../../../stores/toasts'
import { useWorkspace } from '../workspace'
import { useWorkspaceManager } from '../workspaces/manager'

// «Traer un respaldo» a un espacio nuevo. Se elige el archivo, se analiza solo, se mira qué trae y se crea
// el espacio: nada se guarda hasta ese último clic.
const workspace = useWorkspace()
const manager = useWorkspaceManager()
const router = useRouter()
const toasts = useToastStore()
const { hidden, amountsHidden } = useHideBalances()

const zones = [
  { value: '-06:00', label: 'Honduras' },
  { value: '+00:00', label: 'UTC' },
] as const
const few = 4

const picker = ref<HTMLInputElement>()
const file = shallowRef<File>()
const preview = shallowRef<BackupPreview>()
const name = ref('')
const zone = ref<string>('-06:00')
const busy = ref<'reading' | 'creating'>()
const error = ref('')
/** Se pidió crear y no se supo si se creó: el nombre ya no se cambia, porque podría existir con él. */
const unsure = ref(false)
/** Con los importes ocultos, se pidió verlos para revisar este respaldo. */
const reveal = ref(false)
const all = ref(false)
const dragging = ref(false)
let left = false
onUnmounted(() => (left = true))

const canWrite = computed(() => workspace.value?.role !== 'viewer')
const existing = computed(() => !unsure.value && preview.value?.existingWorkspaceId)
const existingName = computed(
  () => manager.spaces.value.find((space) => space.id === existing.value)?.name,
)
const accounts = computed(() => {
  const list = preview.value?.accounts ?? []
  // Una sola más no merece un botón.
  return all.value || list.length <= few + 1 ? list : list.slice(0, few)
})
const count = (value: number, one: string, many: string) =>
  `${new Intl.NumberFormat('es-HN').format(value)}\u00A0${value === 1 ? one : many}`
const counts = computed(() =>
  preview.value
    ? [
        count(preview.value.accounts.length, 'cuenta', 'cuentas'),
        count(preview.value.categories.length, 'categoría', 'categorías'),
        count(preview.value.movementCount, 'movimiento', 'movimientos'),
      ].join(' · ')
    : '',
)
const money = (minor: string, currency: string, masked: boolean) =>
  masked && !reveal.value ? '••••' : formatAmount(minor, currency)
function sample(movement: BackupMovement) {
  const account = preview.value?.accounts.find((item) => item.id === movement.accountId)
  return {
    title: movementKinds[movement.kind] ?? 'Movimiento',
    detail: [
      movement.cancelled ? 'Anulado' : '',
      account?.name,
      formatDateTime(new Date(movement.occurredAt)),
      movement.note.trim(),
    ]
      .filter(Boolean)
      .join(' · '),
    amount: account ? money(movement.amountMinor, account.currency, amountsHidden.value) : '',
  }
}

/** El nombre que tenía el espacio; si ya hay uno que se llama igual, se dice que este es el del respaldo. */
async function suggest(from: File) {
  const base = (await spaceNameIn(from)) || (isNative(from) ? 'Respaldo' : 'Money Manager')
  const taken = new Set(manager.spaces.value.map((space) => space.name.trim().toLowerCase()))
  const fit = (tail: string) => base.slice(0, 100 - tail.length) + tail
  let option = fit('')
  for (let i = 1; taken.has(option.toLowerCase()); i++)
    option = fit(i === 1 ? ' (respaldo)' : ` (respaldo ${i})`)
  return option
}
async function take(next?: File | null) {
  dragging.value = false
  if (busy.value || !next || !canWrite.value) return
  error.value = isBackup(next) ? '' : 'Elige un .pisto.json o un .mmbackup de hasta 8 MB.'
  if (error.value) return
  file.value = next
  preview.value = undefined
  unsure.value = reveal.value = all.value = false
  name.value = await suggest(next)
  await read()
}
function onPick(event: Event) {
  const input = event.target as HTMLInputElement
  void take(input.files?.[0])
  input.value = '' // Elegir otra vez el mismo también cuenta.
}
const message = (cause: unknown) =>
  cause instanceof Error ? cause.message : 'No pudimos procesar el respaldo. Inténtalo de nuevo.'

async function read() {
  if (!file.value || !workspace.value || busy.value) return
  busy.value = 'reading'
  error.value = ''
  preview.value = undefined
  try {
    preview.value = await reviewBackup(workspace.value.id, file.value, zone.value)
  } catch (cause) {
    error.value = message(cause)
  } finally {
    busy.value = undefined
  }
}

async function open(id: string) {
  await manager.refresh(id)
  if (left && router.currentRoute.value.name !== 'backup-import') return
  await router.push({ path: '/dashboard', query: { workspace: id } })
}
async function create() {
  if (!preview.value || !file.value || !workspace.value || busy.value) return
  const already = existing.value
  const title = name.value.trim()
  if (!already && !title) {
    error.value = 'Escribe un nombre para el espacio.'
    document.getElementById('import-name')?.focus()
    return
  }
  busy.value = 'creating'
  manager.busy.value = true
  error.value = ''
  let created = already || ''
  try {
    created ||= await importBackup(workspace.value.id, file.value, zone.value, title)
    busy.value = undefined
    manager.busy.value = false
    await open(created)
    if (!already) toasts.info(`«${title}» ya está listo.`)
  } catch (cause) {
    if (created)
      error.value = 'Tu espacio ya está creado, pero no pudimos abrirlo. Recarga la página.'
    else if (wasRejected(cause)) error.value = message(cause)
    else {
      unsure.value = true
      error.value = 'No llegó la respuesta. Si lo intentas de nuevo, no se duplica nada.'
    }
  } finally {
    busy.value = undefined
    manager.busy.value = false
  }
}
onBeforeRouteLeave(() => {
  if (busy.value !== 'creating') {
    // Al salir de un intento dudoso, la lista de espacios dice si llegó a crearse.
    if (unsure.value) void manager.refresh().catch(() => {})
    return true
  }
  toasts.info('Se está creando tu espacio. Espera un momento.')
  return false
})

const action = computed(() =>
  busy.value === 'reading'
    ? 'Analizando…'
    : busy.value === 'creating'
      ? 'Creando el espacio…'
      : !preview.value
        ? 'Analizar otra vez'
        : existing.value
          ? existingName.value
            ? `Abrir «${existingName.value}»`
            : 'Abrir su espacio'
          : unsure.value
            ? 'Intentar otra vez'
            : 'Crear espacio',
)
const hint = computed(() =>
  busy.value === 'reading'
    ? 'Se está leyendo el archivo. Aún no se guarda nada.'
    : preview.value && !existing.value
      ? 'Tus espacios actuales no se tocan.'
      : '',
)
</script>

<template>
  <section class="page">
    <header class="detail-head">
      <RouterLink to="/dashboard/backups" class="icon-button" aria-label="Respaldos">
        <ArrowLeft :size="22" aria-hidden="true" />
      </RouterLink>
      <h1>Traer un respaldo</h1>
    </header>
    <input
      ref="picker"
      type="file"
      accept=".mmbackup,.pisto.json,.json"
      hidden
      aria-label="Archivo del respaldo"
      @change="onPick"
    />

    <p v-if="!canWrite" class="card muted">
      Aquí solo puedes mirar: para traer un respaldo cambia a un espacio tuyo.
    </p>

    <div v-else-if="!file" class="pair-layout">
      <div
        class="card dropzone"
        :class="{ 'is-over': dragging }"
        @dragover.prevent="dragging = true"
        @dragleave="dragging = false"
        @drop.prevent="(event) => take(event.dataTransfer?.files[0])"
      >
        <Upload :size="30" aria-hidden="true" />
        <p class="drop-hint"><strong>Suelta aquí tu archivo</strong></p>
        <button type="button" class="btn btn-primary" @click="picker?.click()">
          Elegir archivo
        </button>
        <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      </div>
      <ul class="facts">
        <li>
          <FileText :size="16" aria-hidden="true" />
          Un .pisto.json guardado con Pisto, o un .mmbackup de Money Manager. Hasta 8 MB.
        </li>
        <li>
          <Eye :size="16" aria-hidden="true" />
          Verás qué trae antes de guardar nada.
        </li>
        <li>
          <Layers :size="16" aria-hidden="true" />
          Va a un espacio nuevo. Los que ya tienes no se tocan.
        </li>
      </ul>
    </div>

    <form v-else class="import-layout" novalidate @submit.prevent="preview ? create() : read()">
      <div class="card import-head">
        <div class="import-file">
          <FileText :size="26" aria-hidden="true" />
          <p>
            <strong>{{ file.name }}</strong>
            <span class="muted small">
              {{ isNative(file) ? 'Respaldo de Pisto' : 'Respaldo de Money Manager' }}
            </span>
          </p>
          <button type="button" class="link-button" :disabled="!!busy" @click="picker?.click()">
            Cambiar
          </button>
        </div>
        <div v-if="!isNative(file)" class="field">
          <span class="group-label">Las fechas del archivo están en hora de</span>
          <SegmentedControl
            v-model="zone"
            :options="zones"
            label="Hora de las fechas del archivo"
            name="import-zone"
            :disabled="!!busy || unsure"
            @update:model-value="read"
          />
        </div>
        <template v-if="preview">
          <p v-if="existing" class="import-file" role="status">
            <CircleCheck :size="24" aria-hidden="true" />
            <span>
              <strong>Este respaldo ya lo trajiste</strong>
              {{ existingName ? `Está en «${existingName}».` : 'Ya tiene su espacio.' }}
              No hace falta crear otro.
            </span>
          </p>
          <template v-else>
            <label class="field">
              <span>Se creará el espacio</span>
              <input
                id="import-name"
                v-model="name"
                maxlength="100"
                autocomplete="off"
                :disabled="!!busy || unsure"
              />
            </label>
            <p class="tabular import-counts">{{ counts }}</p>
          </template>
        </template>
      </div>

      <div v-if="busy === 'reading'" class="skeleton-list import-review" aria-hidden="true">
        <div v-for="n in 4" :key="n" class="skeleton-row">
          <span class="skeleton" :style="{ width: `${70 - n * 9}%`, height: '18px' }" />
        </div>
      </div>
      <div v-else-if="preview && !existing" class="import-review">
        <div v-if="preview.accounts.length" class="card">
          <div v-if="hidden || amountsHidden" class="card-line">
            <span class="muted small">{{
              reveal ? 'Importes a la vista' : 'Importes ocultos'
            }}</span>
            <button type="button" class="link-button" @click="reveal = !reveal">
              {{ reveal ? 'Ocultar' : 'Mostrar' }}
            </button>
          </div>
          <ul class="pair-list" aria-label="Cuentas">
            <li v-for="account in accounts" :key="account.id">
              <span>
                {{ account.name }}
                <small v-if="account.archived">Archivada</small>
              </span>
              <strong class="tabular">{{
                money(account.expectedMinor, account.currency, hidden)
              }}</strong>
            </li>
          </ul>
          <button
            v-if="accounts.length < preview.accounts.length"
            type="button"
            class="link-button"
            @click="all = true"
          >
            Ver las {{ preview.accounts.length }} cuentas
          </button>
        </div>

        <div class="row-card">
          <!-- Los de otra app cambian cómo se leen las cifras: van a la vista. -->
          <RowFold
            v-if="preview.warnings.length"
            class="is-warning"
            :icon="TriangleAlert"
            :title="count(preview.warnings.length, 'aviso', 'avisos') + ' antes de crear'"
            :open="!isNative(file)"
          >
            <p v-for="warning in preview.warnings" :key="warning" class="small">{{ warning }}</p>
          </RowFold>
          <RowFold v-if="preview.categories.length" :icon="Shapes" title="Categorías">
            <ul class="pair-list">
              <li v-for="category in preview.categories" :key="category.id">
                <span>
                  {{ category.name }}
                  <small v-if="category.archived">Archivada</small>
                </span>
                <span class="muted">{{ category.kind === 'income' ? 'Ingreso' : 'Gasto' }}</span>
              </li>
            </ul>
          </RowFold>
          <RowFold v-if="preview.samples.length" :icon="List" title="Ejemplos de movimientos">
            <ul class="pair-list">
              <li v-for="item in preview.samples.map(sample)" :key="item.detail + item.amount">
                <span>
                  {{ item.title }}
                  <small>{{ item.detail }}</small>
                </span>
                <strong class="tabular">{{ item.amount }}</strong>
              </li>
            </ul>
          </RowFold>
        </div>
      </div>

      <div class="import-action">
        <p v-if="error" class="form-error" role="alert">{{ error }}</p>
        <p v-else class="muted small" role="status">{{ hint }}</p>
        <button type="submit" class="btn btn-primary" :disabled="!!busy" :aria-busy="!!busy">
          <span v-if="busy" class="spinner" aria-hidden="true" />
          {{ action }}
        </button>
      </div>
    </form>
  </section>
</template>
