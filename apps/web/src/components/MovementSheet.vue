<script setup lang="ts">
import { computed, nextTick, ref, watch } from 'vue'
import { Search, X } from '@lucide/vue'
import {
  DialogClose,
  DialogContent,
  DialogDescription,
  DialogOverlay,
  DialogPortal,
  DialogRoot,
  DialogTitle,
} from 'reka-ui'
import { listAccounts, type Account } from '../lib/accounts'
import { ApiError } from '../lib/api'
import { listCategories, type Category } from '../lib/categories'
import {
  filterCategories,
  movementParts,
  occurredAtFor,
  rankCategories,
  toDateInput,
  whenOf,
  type When,
} from '../lib/movementForm'
import { currencySymbol, formatTypedAmount, parseAmountMinor, typedFromMinor } from '../lib/money'
import {
  createMovement,
  listMovements,
  movementKinds,
  updateMovement,
  type Movement,
  type MovementChanges,
  type MovementKind,
} from '../lib/transactions'
import { useToastStore } from '../stores/toasts'
import { useUiStore } from '../stores/ui'
import CategoryDot from './CategoryDot.vue'

const props = defineProps<{
  workspace: { id: string; base_currency: string; role: string; name?: string }
}>()
const ui = useUiStore()
const toasts = useToastStore()

const editing = computed<Movement | null>(() => ui.sheetMovement)
const kind = ref<MovementKind>('expense')
const amount = ref('')
const accountId = ref('')
const destinationId = ref('')
const categoryId = ref('')
const when = ref<When>('today')
const picked = ref('')
const note = ref('')
const noteOpen = ref(false)
const query = ref('')
const showAll = ref(false)

const accounts = ref<Account[]>([])
const categories = ref<Category[]>([])
const recent = ref<Movement[]>([])
const loaded = ref(false)
const loadFailed = ref(false)
const busy = ref(false)
const error = ref('')
const justSaved = ref(false)
const amountInput = ref<HTMLInputElement | null>(null)

/** Datos congelados del primer intento: si la respuesta es dudosa se reintenta exactamente lo mismo. */
const attempt = ref<{ data: MovementChanges; operationId: string } | null>(null)
const locked = computed(() => busy.value || attempt.value !== null)
const uncertain = ref(false)
let operationId: string = crypto.randomUUID()
const abort = new AbortController()

const activeAccounts = computed(() => accounts.value.filter((a) => !a.archived_at))
const account = computed(() => activeAccounts.value.find((a) => a.id === accountId.value))
const currency = computed(() => account.value?.currency ?? props.workspace.base_currency)
const destinations = computed(() =>
  activeAccounts.value.filter(
    (a) => a.id !== accountId.value && a.currency === account.value?.currency,
  ),
)
const ranked = computed(() => rankCategories(categories.value, recent.value, kind.value))
const visible = computed(() => {
  if (query.value.trim()) return filterCategories(ranked.value, query.value)
  return showAll.value ? ranked.value : ranked.value.slice(0, 8)
})
const minor = computed(() => {
  const text = amount.value.endsWith('.') ? amount.value.slice(0, -1) : amount.value
  if (!text) return null
  try {
    const value = BigInt(parseAmountMinor(text))
    return value > 0n ? value : null
  } catch {
    return null
  }
})
const ready = computed(
  () =>
    loaded.value &&
    !!account.value &&
    minor.value !== null &&
    (kind.value === 'transfer'
      ? destinations.value.some((a) => a.id === destinationId.value)
      : ranked.value.some((c) => c.id === categoryId.value)),
)
const missingAccount = computed(() => !!editing.value && loaded.value && !account.value)
const lastAccountKey = computed(() => `pisto.lastAccount.${props.workspace.id}`)

function remembered() {
  try {
    return localStorage.getItem(lastAccountKey.value) ?? ''
  } catch {
    return ''
  }
}
function remember(id: string) {
  try {
    localStorage.setItem(lastAccountKey.value, id)
  } catch {
    /* Es solo una comodidad. */
  }
}

function reset(keepDate = false) {
  attempt.value = null
  uncertain.value = false
  operationId = crypto.randomUUID()
  amount.value = ''
  categoryId.value = ''
  destinationId.value = kind.value === 'transfer' ? (destinations.value[0]?.id ?? '') : ''
  note.value = ''
  noteOpen.value = false
  query.value = ''
  showAll.value = false
  error.value = ''
  if (!keepDate) {
    when.value = 'today'
    picked.value = toDateInput(new Date())
  }
}

/** Rellena la hoja con el movimiento que se corrige; lo que ya no está activo queda sin elegir. */
function prefill(movement: Movement) {
  const { source, target } = movementParts(movement)
  kind.value = movement.kind === 'opening_balance' ? 'expense' : movement.kind
  accountId.value = activeAccounts.value.some((a) => a.id === source.account_id)
    ? source.account_id
    : ''
  destinationId.value =
    movement.kind === 'transfer' && activeAccounts.value.some((a) => a.id === target.account_id)
      ? target.account_id
      : ''
  categoryId.value = ranked.value.some((c) => c.id === movement.category_id)
    ? (movement.category_id ?? '')
    : ''
  const value = BigInt(target.amount_minor)
  amount.value = typedFromMinor(value)
  note.value = movement.note
  noteOpen.value = movement.note.length > 0
  const date = new Date(movement.occurred_at)
  when.value = whenOf(date)
  picked.value = toDateInput(date)
}

async function load() {
  loaded.value = false
  loadFailed.value = false
  try {
    const [a, c, r] = await Promise.all([
      listAccounts(props.workspace.id, abort.signal, 'all'),
      listCategories(props.workspace.id, abort.signal, 'all'),
      // El historial solo ordena las categorías; sin él salen por orden alfabético.
      editing.value
        ? Promise.resolve(null)
        : listMovements(props.workspace.id, { offset: 0, limit: 100 }, abort.signal).catch(
            () => null,
          ),
    ])
    accounts.value = a
    categories.value = c
    recent.value = r?.items ?? []
    loaded.value = true
    if (editing.value) prefill(editing.value)
    else if (!account.value)
      accountId.value =
        activeAccounts.value.find((x) => x.id === remembered())?.id ??
        activeAccounts.value[0]?.id ??
        ''
  } catch {
    loadFailed.value = true
  }
}

watch(
  () => ui.sheetOpen,
  async (open) => {
    if (!open) return
    kind.value = 'expense'
    accountId.value = ''
    reset()
    justSaved.value = false
    busy.value = false
    await load()
    await nextTick()
    amountInput.value?.focus()
  },
)

function setKind(value: MovementKind) {
  if (locked.value || editing.value) return
  kind.value = value
  categoryId.value = ''
  query.value = ''
  showAll.value = false
  destinationId.value = value === 'transfer' ? (destinations.value[0]?.id ?? '') : ''
}
watch(accountId, () => {
  if (kind.value === 'transfer' && !destinations.value.some((a) => a.id === destinationId.value))
    destinationId.value = destinations.value[0]?.id ?? ''
})

function onAmount(event: Event) {
  const input = event.target as HTMLInputElement
  // Solo dígitos y un separador decimal; máximo 9 dígitos y 2 decimales (como el teclado del móvil).
  let text = input.value.replace(',', '.').replace(/[^\d.]/g, '')
  const dot = text.indexOf('.')
  if (dot >= 0) text = `${text.slice(0, dot + 1)}${text.slice(dot + 1).replace(/\./g, '')}`
  const [units = '', cents] = text.split('.')
  text = cents === undefined ? units.slice(0, 9) : `${units.slice(0, 9)}.${cents.slice(0, 2)}`
  if (text.startsWith('.')) text = `0${text}`
  if (text.length > 1 && /^0\d/.test(text)) text = text.replace(/^0+/, '') || '0'
  amount.value = text
  input.value = text
  error.value = ''
  justSaved.value = false
}

function choose(value: When) {
  if (locked.value) return
  when.value = value
}

function build(): MovementChanges {
  if (minor.value === null || !account.value) throw new Error('Escribe un importe mayor que cero.')
  if (kind.value !== 'transfer' && !ranked.value.some((c) => c.id === categoryId.value))
    throw new Error('Selecciona una categoría.')
  if (kind.value === 'transfer' && !destinations.value.some((a) => a.id === destinationId.value))
    throw new Error('Selecciona otra cuenta activa de la misma moneda.')
  const original = editing.value ? new Date(editing.value.occurred_at) : null
  return {
    kind: kind.value,
    accountId: account.value.id,
    ...(kind.value === 'transfer'
      ? { destinationAccountId: destinationId.value }
      : { categoryId: categoryId.value }),
    amountMinor: minor.value.toString(),
    occurredAt: occurredAtFor(when.value, picked.value, original).toISOString(),
    note: note.value,
  }
}

async function submit(another = false) {
  if (busy.value || (!ready.value && !attempt.value)) return
  error.value = ''
  let data: MovementChanges
  try {
    data = attempt.value?.data ?? build()
  } catch (cause) {
    error.value = cause instanceof Error ? cause.message : 'Revisa los datos del movimiento.'
    return
  }
  attempt.value ??= { data, operationId }
  busy.value = true
  try {
    const saved = editing.value
      ? await updateMovement(props.workspace.id, editing.value.id, data, abort.signal)
      : await createMovement(
          props.workspace.id,
          { ...data, operationId: attempt.value.operationId },
          abort.signal,
        )
    if (!editing.value) remember(data.accountId)
    ui.notifyChanged()
    toasts.info(
      saved.deleted_at
        ? 'Este movimiento ya existe y está anulado.'
        : editing.value
          ? 'Movimiento corregido.'
          : 'Movimiento registrado.',
    )
    if (another && !editing.value) {
      reset(true)
      justSaved.value = true
      await nextTick()
      amountInput.value?.focus()
    } else ui.closeMovementSheet()
  } catch (cause) {
    // Un rechazo definitivo (4xx, salvo conflicto) permite corregir y reintentar; ante la
    // duda se conservan los mismos datos y el mismo identificador, y la hoja se bloquea.
    const definitive =
      cause instanceof ApiError && cause.status >= 400 && cause.status < 500 && cause.status !== 409
    error.value =
      cause instanceof ApiError
        ? cause.message
        : 'No pudimos guardar el movimiento. Revisa tu conexión.'
    if (definitive) attempt.value = null
    else uncertain.value = true
  } finally {
    busy.value = false
  }
}

function onInteractOutside(event: Event) {
  if (locked.value) event.preventDefault()
}
function onOpenAutoFocus(event: Event) {
  event.preventDefault()
  amountInput.value?.focus()
}
function close() {
  if (!busy.value) ui.closeMovementSheet()
}
const title = computed(() => (editing.value ? 'Corregir movimiento' : 'Nuevo movimiento'))
const kinds: MovementKind[] = ['expense', 'income', 'transfer']
</script>

<template>
  <DialogRoot :open="ui.sheetOpen" @update:open="(open) => !open && close()">
    <DialogPortal>
      <DialogOverlay class="overlay" />
      <DialogContent
        class="sheet sheet-side movement-sheet"
        @interact-outside="onInteractOutside"
        @escape-key-down="onInteractOutside"
        @open-auto-focus="onOpenAutoFocus"
      >
        <div class="sheet-head">
          <DialogTitle class="sheet-title">{{ title }}</DialogTitle>
          <DialogClose class="icon-button" aria-label="Cerrar" :disabled="busy">
            <X :size="20" aria-hidden="true" />
          </DialogClose>
        </div>
        <p v-if="workspace.name" class="muted small">
          Espacio: {{ workspace.name }} · {{ workspace.base_currency }}
        </p>
        <DialogDescription class="visually-hidden">
          Tipo, importe, categoría, cuenta y fecha del movimiento.
        </DialogDescription>

        <form class="movement-form" novalidate @submit.prevent="submit()">
          <p v-if="editing" class="chip-fixed">{{ movementKinds[kind] }}</p>
          <fieldset v-else class="segmented" :disabled="locked">
            <legend class="visually-hidden">Tipo de movimiento</legend>
            <label
              v-for="option in kinds"
              :key="option"
              :class="{ 'is-selected': kind === option }"
            >
              <input
                type="radio"
                name="kind"
                class="visually-hidden"
                :value="option"
                :checked="kind === option"
                @change="setKind(option)"
              />
              {{ movementKinds[option] }}
            </label>
          </fieldset>

          <div class="amount-row">
            <span class="amount-symbol" aria-hidden="true">{{ currencySymbol(currency) }}</span>
            <label class="visually-hidden" for="movement-amount">Importe en {{ currency }}</label>
            <input
              id="movement-amount"
              ref="amountInput"
              class="amount-input tabular"
              type="text"
              inputmode="decimal"
              autocomplete="off"
              placeholder="0"
              :value="amount"
              :disabled="locked"
              @input="onAmount"
            />
          </div>
          <p class="amount-echo muted tabular" aria-live="polite">
            <template v-if="amount">{{ currency }} {{ formatTypedAmount(amount) }}</template>
            <template v-else>&nbsp;</template>
          </p>
          <p v-if="justSaved" class="saved-note" role="status">Guardado. Puedes añadir otro.</p>

          <p v-if="loadFailed" class="form-error" role="alert">
            No pudimos cargar tus cuentas y categorías.
            <button type="button" class="btn btn-ghost btn-small" @click="load">Reintentar</button>
          </p>
          <p v-else-if="!loaded" class="muted" role="status">Cargando…</p>
          <template v-else>
            <template v-if="kind !== 'transfer'">
              <div class="search-field">
                <Search :size="18" aria-hidden="true" />
                <label class="visually-hidden" for="category-search">Buscar categoría</label>
                <input
                  id="category-search"
                  v-model="query"
                  type="search"
                  placeholder="Buscar categoría"
                  autocomplete="off"
                  :disabled="locked"
                />
              </div>
              <p class="group-label">
                {{ query.trim() ? 'Resultados' : showAll ? 'Todas las categorías' : 'Más usadas' }}
              </p>
              <p v-if="!visible.length" class="muted">No hay categorías para esa búsqueda.</p>
              <div v-else class="chip-row" role="group" aria-label="Categoría">
                <button
                  v-for="category in visible"
                  :key="category.id"
                  type="button"
                  class="chip"
                  :class="{ 'is-selected': categoryId === category.id }"
                  :aria-pressed="categoryId === category.id"
                  :disabled="locked"
                  @click="categoryId = category.id"
                >
                  <CategoryDot :icon="category.icon" :color="category.color" :size="24" />
                  {{ category.name }}
                </button>
              </div>
              <button
                v-if="!query.trim() && ranked.length > 8"
                type="button"
                class="btn btn-ghost btn-small align-start"
                @click="showAll = !showAll"
              >
                {{ showAll ? 'Ver menos' : `Ver todas (${ranked.length})` }}
              </button>
            </template>

            <div class="field-grid">
              <label class="field">
                <span>{{ kind === 'transfer' ? 'De' : 'Cuenta' }}</span>
                <select v-model="accountId" :disabled="locked">
                  <option v-if="!account" value="" disabled>Elegir</option>
                  <option v-for="item in activeAccounts" :key="item.id" :value="item.id">
                    {{ item.name }} · {{ item.currency }}
                  </option>
                </select>
              </label>
              <label v-if="kind === 'transfer'" class="field">
                <span>A</span>
                <select v-model="destinationId" :disabled="locked">
                  <option v-if="!destinationId" value="" disabled>Elegir</option>
                  <option v-for="item in destinations" :key="item.id" :value="item.id">
                    {{ item.name }} · {{ item.currency }}
                  </option>
                </select>
              </label>
            </div>
            <p v-if="missingAccount" class="form-error" role="alert">
              La cuenta de este movimiento ya no está activa. Elige otra o restáurala desde Cuentas.
            </p>

            <div class="chip-row" role="group" aria-label="Fecha">
              <button
                v-for="option in [
                  ['today', 'Hoy'],
                  ['yesterday', 'Ayer'],
                  ['other', 'Otra fecha'],
                ] as const"
                :key="option[0]"
                type="button"
                class="chip"
                :class="{ 'is-selected': when === option[0] }"
                :aria-pressed="when === option[0]"
                :disabled="locked"
                @click="choose(option[0])"
              >
                {{ option[1] }}
              </button>
            </div>
            <label v-if="when === 'other'" class="field">
              <span>Fecha</span>
              <input v-model="picked" type="date" :disabled="locked" />
            </label>

            <button
              v-if="!noteOpen"
              type="button"
              class="btn btn-ghost btn-small align-start"
              :disabled="locked"
              @click="noteOpen = true"
            >
              + Añadir nota
            </button>
            <label v-else class="field">
              <span>Nota</span>
              <textarea v-model="note" rows="2" maxlength="1000" :disabled="locked" />
            </label>
          </template>

          <p v-if="error" class="form-error" role="alert">{{ error }}</p>
          <p v-if="uncertain && !busy" class="muted" role="status">
            La respuesta no fue concluyente. Reintenta el mismo movimiento; si sales, revisa el
            historial antes de crear otro.
          </p>

          <div class="sheet-actions">
            <button type="submit" class="btn btn-primary" :disabled="busy || (!ready && !attempt)">
              {{
                busy
                  ? 'Guardando…'
                  : attempt
                    ? 'Reintentar'
                    : editing
                      ? 'Guardar cambios'
                      : 'Guardar'
              }}
            </button>
            <button
              v-if="!editing && !attempt"
              type="button"
              class="btn btn-ghost"
              :disabled="busy || !ready"
              @click="submit(true)"
            >
              Guardar y añadir otro
            </button>
          </div>
        </form>
      </DialogContent>
    </DialogPortal>
  </DialogRoot>
</template>
