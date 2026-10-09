<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { Plus, Pencil, Ban, History } from '@lucide/vue'
import { listAccounts, type Account } from '../lib/accounts'
import { listCategories, type Category } from '../lib/categories'
import type { Identity } from '../lib/api'
import {
  cancelMovement,
  createMovement,
  dateBoundary,
  getMovementRevisions,
  listMovements,
  movementKinds,
  updateMovement,
  type Movement,
  type MovementChanges,
  type MovementFilters,
  type MovementPage,
  type MovementRevision,
} from '../lib/transactions'
import { formatMoney } from '../lib/money'
import MovementForm from './MovementForm.vue'
const props = defineProps<{ workspace: Identity['workspaces'][number]; lookupVersion: number }>()
const emit = defineEmits<{ changed: [] }>()
const accounts = ref<Account[]>([]),
  categories = ref<Category[]>([])
const page = ref<MovementPage | null>(null)
const loading = ref(false),
  lookupReady = ref(false),
  lookupLoading = ref(false),
  saving = ref(false),
  formOpen = ref(false)
const historyError = ref(''),
  lookupError = ref(''),
  saveError = ref(''),
  message = ref('')
const editing = ref<Movement | null>(null),
  operationId = ref('')
const filterKind = ref(''),
  filterAccount = ref(''),
  filterCategory = ref(''),
  fromDate = ref(''),
  toDate = ref(''),
  includeCancelled = ref(false)
const applied = ref<MovementFilters>({ offset: 0 })
const revisions = ref<Record<string, MovementRevision[]>>({}),
  revisionBusy = ref(''),
  revisionError = ref('')
const abort = new AbortController()
let historyRequest = 0,
  lookupRequest = 0
const canWrite = computed(() => ['owner', 'admin', 'member'].includes(props.workspace.role))
const dateLabel = (value: string) => new Date(value).toLocaleString('es-HN')
async function loadHistory() {
  const request = ++historyRequest
  loading.value = true
  historyError.value = ''
  try {
    const result = await listMovements(props.workspace.id, applied.value, abort.signal)
    if (request === historyRequest) page.value = result
  } catch (cause) {
    if (!abort.signal.aborted && request === historyRequest)
      historyError.value =
        cause instanceof Error ? cause.message : 'No pudimos cargar el historial.'
  } finally {
    if (request === historyRequest) loading.value = false
  }
}
async function loadLookups() {
  const request = ++lookupRequest
  lookupLoading.value = true
  lookupError.value = ''
  try {
    const [a, c] = await Promise.all([
      listAccounts(props.workspace.id, abort.signal, 'all'),
      listCategories(props.workspace.id, abort.signal, 'all'),
    ])
    if (request === lookupRequest) {
      accounts.value = a
      categories.value = c
      lookupReady.value = true
    }
  } catch (cause) {
    if (!abort.signal.aborted && request === lookupRequest)
      lookupError.value =
        cause instanceof Error ? cause.message : 'No pudimos cargar cuentas y categorías.'
  } finally {
    if (request === lookupRequest) lookupLoading.value = false
  }
}
function applyFilters() {
  try {
    const from = dateBoundary(fromDate.value),
      to = dateBoundary(toDate.value, true)
    if (from && to && from >= to)
      throw new Error('La fecha inicial no puede ser posterior a la final.')
    applied.value = {
      kind: filterKind.value || undefined,
      accountId: filterAccount.value || undefined,
      categoryId: filterCategory.value || undefined,
      from,
      to,
      includeCancelled: includeCancelled.value,
      offset: 0,
    }
    void loadHistory()
  } catch (cause) {
    historyError.value = cause instanceof Error ? cause.message : 'Revisa los filtros.'
  }
}
function resetFilters() {
  filterKind.value = ''
  filterAccount.value = ''
  filterCategory.value = ''
  fromDate.value = ''
  toDate.value = ''
  includeCancelled.value = false
  applyFilters()
}
function paginate(direction: number) {
  if (!page.value) return
  applied.value = {
    ...applied.value,
    offset: Math.max(0, page.value.offset + direction * page.value.limit),
  }
  void loadHistory()
}
function open(movement: Movement | null) {
  editing.value = movement
  operationId.value = crypto.randomUUID()
  saveError.value = ''
  message.value = ''
  formOpen.value = true
}
function close() {
  formOpen.value = false
  saveError.value = ''
}
async function refreshAfterWrite() {
  emit('changed')
  applied.value = { ...applied.value, offset: 0 }
  revisions.value = {}
  await Promise.all([loadHistory(), loadLookups()])
}
async function save(data: MovementChanges) {
  if (saving.value) return
  saving.value = true
  saveError.value = ''
  try {
    const saved = editing.value
      ? await updateMovement(props.workspace.id, editing.value.id, data, abort.signal)
      : await createMovement(
          props.workspace.id,
          { ...data, operationId: operationId.value },
          abort.signal,
        )
    message.value = saved.deleted_at
      ? 'Este movimiento ya existe y está anulado.'
      : editing.value
        ? 'Movimiento corregido.'
        : 'Movimiento registrado.'
    formOpen.value = false
    await refreshAfterWrite()
  } catch (cause) {
    if (!abort.signal.aborted)
      saveError.value = cause instanceof Error ? cause.message : 'No pudimos guardar el movimiento.'
  } finally {
    saving.value = false
  }
}
async function cancel(movement: Movement) {
  if (
    saving.value ||
    !window.confirm(
      '¿Anular este movimiento? Se actualizarán los saldos y el registro se conservará en el historial.',
    )
  )
    return
  saving.value = true
  saveError.value = ''
  try {
    await cancelMovement(props.workspace.id, movement.id, abort.signal)
    message.value = 'Movimiento anulado; los saldos se actualizaron.'
    await refreshAfterWrite()
  } catch (cause) {
    if (!abort.signal.aborted)
      saveError.value = cause instanceof Error ? cause.message : 'No pudimos anular el movimiento.'
  } finally {
    saving.value = false
  }
}
async function showRevisions(id: string) {
  if (revisions.value[id]) {
    delete revisions.value[id]
    return
  }
  revisionBusy.value = id
  revisionError.value = ''
  try {
    revisions.value[id] = await getMovementRevisions(props.workspace.id, id, abort.signal)
  } catch (cause) {
    if (!abort.signal.aborted)
      revisionError.value =
        cause instanceof Error ? cause.message : 'No pudimos cargar los cambios.'
  } finally {
    revisionBusy.value = ''
  }
}
watch(
  () => props.lookupVersion,
  () => {
    void loadLookups()
    void loadHistory()
  },
)
onMounted(() => {
  void loadHistory()
  void loadLookups()
})
onUnmounted(() => abort.abort())
</script>
<template>
  <section class="accounts-section" :aria-label="`Movimientos de ${workspace.name}`">
    <div class="section-heading">
      <h2>{{ workspace.name }} · Movimientos</h2>
      <button
        v-if="canWrite && !formOpen"
        type="button"
        :disabled="saving || !lookupReady || lookupLoading || !accounts.some((a) => !a.archived_at)"
        @click="open(null)"
      >
        <Plus :size="18" aria-hidden="true" />Nuevo movimiento
      </button>
    </div>
    <p v-if="lookupReady && !accounts.some((a) => !a.archived_at)">
      Crea o restaura una cuenta activa para registrar movimientos.
    </p>
    <div v-if="lookupError" class="form-error" role="alert">
      <p>{{ lookupError }}</p>
      <button type="button" @click="loadLookups">Reintentar cuentas y categorías</button>
    </div>
    <p v-if="saveError" class="form-error" role="alert">{{ saveError }}</p>
    <p v-if="message" role="status">{{ message }}</p>
    <MovementForm
      v-if="formOpen"
      :key="editing?.id ?? operationId"
      :movement="editing"
      :accounts="accounts"
      :categories="categories"
      :busy="saving || lookupLoading"
      @save="save"
      @cancel="close"
    />
    <form
      class="history-filters"
      aria-label="Filtros de movimientos"
      @submit.prevent="applyFilters"
    >
      <label
        >Tipo<select v-model="filterKind" name="filterKind">
          <option value="">Todos</option>
          <option v-for="(label, value) in movementKinds" :key="value" :value="value">
            {{ label }}
          </option>
        </select></label
      >
      <label
        >Cuenta<select v-model="filterAccount" name="filterAccount">
          <option value="">Todas</option>
          <option v-for="account in accounts" :key="account.id" :value="account.id">
            {{ account.name }}
            {{ account.archived_at ? ' · Archivada' : '' }}
          </option>
        </select></label
      >
      <label
        >Categoría<select v-model="filterCategory" name="filterCategory">
          <option value="">Todas</option>
          <option v-for="category in categories" :key="category.id" :value="category.id">
            {{ category.name }} · {{ category.kind === 'expense' ? 'Gasto' : 'Ingreso' }}
            {{ category.archived_at ? ' · Archivada' : '' }}
          </option>
        </select></label
      >
      <label>Desde<input v-model="fromDate" name="filterFrom" type="date" /></label
      ><label>Hasta<input v-model="toDate" name="filterTo" type="date" /></label>
      <label class="checkbox-label"
        ><input v-model="includeCancelled" type="checkbox" />Mostrar anulados</label
      >
      <div class="form-actions">
        <button type="submit" :disabled="loading || saving">Filtrar</button
        ><button
          type="button"
          class="secondary-button"
          :disabled="loading || saving"
          @click="resetFilters"
        >
          Limpiar
        </button>
      </div>
    </form>
    <p v-if="loading" role="status">Cargando movimientos…</p>
    <div v-if="historyError" role="alert" class="form-error">
      <p>{{ historyError }}</p>
      <button type="button" :disabled="loading" @click="loadHistory">Reintentar historial</button>
    </div>
    <template v-if="page">
      <div class="account-totals">
        <div v-for="total in page.summary" :key="total.currency">
          <strong>{{ total.currency }}</strong>
          <p>
            Ingresos: {{ formatMoney(total.income_minor, total.currency) }}<br />Gastos:
            {{ formatMoney(total.expense_minor, total.currency) }}<br />Neto:
            {{
              formatMoney(
                (BigInt(total.income_minor) - BigInt(total.expense_minor)).toString(),
                total.currency,
              )
            }}
          </p>
        </div>
        <p v-if="!page.summary.length">Sin importes para este filtro.</p>
      </div>
      <p class="form-hint">
        Resumen de movimientos activos filtrados. No suma saldos iniciales ni transferencias como
        ingresos o gastos.
      </p>
      <p v-if="!page.items.length && !loading">No hay movimientos para estos filtros.</p>
      <p v-if="revisionError" role="alert" class="form-error">{{ revisionError }}</p>
      <ul class="account-list">
        <li v-for="movement in page.items" :key="movement.id" class="movement-card">
          <div class="section-heading">
            <div>
              <h3>
                {{ movementKinds[movement.kind]
                }}<template v-if="movement.category_name"> · {{ movement.category_name }}</template>
              </h3>
              <time :datetime="movement.occurred_at">{{ dateLabel(movement.occurred_at) }}</time
              ><strong v-if="movement.deleted_at" class="form-error"> · Anulado</strong>
            </div>
            <div class="form-actions">
              <template
                v-if="canWrite && !movement.deleted_at && movement.kind !== 'opening_balance'"
                ><button
                  type="button"
                  class="secondary-button"
                  :disabled="saving || formOpen || lookupLoading"
                  :aria-label="`Editar movimiento ${movement.id}`"
                  @click="open(movement)"
                >
                  <Pencil :size="18" aria-hidden="true" />Editar</button
                ><button
                  type="button"
                  class="secondary-button"
                  :disabled="saving || formOpen"
                  :aria-label="`Anular movimiento ${movement.id}`"
                  @click="cancel(movement)"
                >
                  <Ban :size="18" aria-hidden="true" />Anular
                </button></template
              ><button
                type="button"
                class="secondary-button"
                :disabled="!!revisionBusy"
                :aria-expanded="!!revisions[movement.id]"
                @click="showRevisions(movement.id)"
              >
                <History :size="18" aria-hidden="true" />{{
                  revisionBusy === movement.id ? 'Cargando…' : 'Cambios'
                }}
              </button>
            </div>
          </div>
          <p v-if="movement.note" class="movement-note">{{ movement.note }}</p>
          <ul class="movement-entries">
            <li v-for="entry in movement.entries" :key="entry.account_id">
              {{ entry.account_name }}:
              <strong>{{ formatMoney(entry.amount_minor, entry.currency) }}</strong>
            </li>
          </ul>
          <div v-if="revisions[movement.id]" class="revision-list">
            <p v-if="!revisions[movement.id]?.length">Sin correcciones ni anulaciones.</p>
            <div v-for="revision in revisions[movement.id]" :key="revision.id">
              <strong
                >{{ revision.action === 'edit' ? 'Corrección' : 'Anulación' }} ·
                {{ dateLabel(revision.created_at) }}</strong
              >
              <p>
                Versión anterior: {{ dateLabel(revision.snapshot.occurred_at) }} ·
                {{ revision.snapshot.note || 'Sin nota' }}
              </p>
              <ul>
                <li v-for="entry in revision.snapshot.entries" :key="entry.account_id">
                  {{
                    accounts.find((account) => account.id === entry.account_id)?.name ?? 'Cuenta'
                  }}: {{ formatMoney(entry.amount_minor, entry.currency) }}
                </li>
              </ul>
            </div>
          </div>
        </li>
      </ul>
      <div class="form-actions">
        <button
          type="button"
          class="secondary-button"
          :disabled="loading || saving || page.offset === 0"
          @click="paginate(-1)"
        >
          Anterior</button
        ><span
          >{{ page.total }} movimientos · Página
          {{ Math.floor(page.offset / page.limit) + 1 }}</span
        ><button
          type="button"
          class="secondary-button"
          :disabled="loading || saving || page.offset + page.limit >= page.total"
          @click="paginate(1)"
        >
          Siguiente
        </button>
      </div>
    </template>
  </section>
</template>
