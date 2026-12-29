<script setup lang="ts">
import { computed, defineAsyncComponent, nextTick, onUnmounted, ref, shallowRef, watch } from 'vue'
import { ListPlus, X } from '@lucide/vue'
import {
  DialogClose,
  DialogContent,
  DialogDescription,
  DialogOverlay,
  DialogPortal,
  DialogRoot,
  DialogTitle,
} from 'reka-ui'
import { useHideBalances } from '../composables/useHideBalances'
import { useKeyboardInset } from '../composables/useKeyboardInset'
import { listAccounts, type Account } from '../lib/accounts'
import { ApiError, maybeCreated, wasRejected } from '../lib/api'
import {
  createCategory,
  listCategories,
  setCategoryArchived,
  type Category,
} from '../lib/categories'
import { needsIcon } from '../lib/categoryRules'
import { addReviewed } from '../lib/reviewed'
import { CategoryGuess } from '../lib/categoryGuess'
import {
  movementParts,
  occurredAtFor,
  rankCategories,
  toDateInput,
  whenOf,
  type When,
} from '../lib/movementForm'
import { formatAmount, typedFromMinor, typedMinor } from '../lib/money'
import { matchingNotes, mergeNotes, noteKey, noteSuggestions } from '../lib/noteSuggestions'
import {
  cancelMovement,
  createMovement,
  getNoteSuggestions,
  listMovements,
  updateMovement,
  type Movement,
  type MovementChanges,
  type MovementKind,
} from '../lib/transactions'
import { lastAccount, saveLastAccount } from '../lib/wallet'
import { useConfirm } from '../stores/confirm'
import { useToastStore } from '../stores/toasts'
import { useUiStore } from '../stores/ui'
import type { CategoryDraft } from './CategorySheet.vue'
import AccountCards, { type AccountPreview } from './movements/AccountCards.vue'
import AmountField from './movements/AmountField.vue'
import CategoryTiles from './movements/CategoryTiles.vue'
import DatePill from './movements/DatePill.vue'
import NotePill from './movements/NotePill.vue'
import SegmentedControl from './ui/SegmentedControl.vue'

// Registrar un movimiento (y corregirlo o repetirlo) en una sola vista: tipo, importe, fecha y nota,
// cuenta y categoría. Mientras falta algo, el botón de guardar dice qué.
//
// Pisto propone sin pisar lo que la persona ya eligió: la última cuenta, la que suele usar con esa
// categoría y la categoría que parece por la nota. Adónde va una transferencia no lo propone: se elige.
const CategorySheet = defineAsyncComponent(() => import('./CategorySheet.vue'))

const props = defineProps<{
  workspace: { id: string; base_currency: string; role: string; name?: string }
}>()
const ui = useUiStore()
const toasts = useToastStore()
const confirm = useConfirm()
const { hidden } = useHideBalances()
const keyboard = useKeyboardInset()

const editing = computed<Movement | null>(() => ui.sheetMovement)
const repeating = computed(() => !!ui.sheetTemplate)
const kind = ref<MovementKind>('expense')
/** Sin comas («1250.5»); en el campo se ve agrupado. */
const amount = ref('')
const accountId = ref('')
const accountChosen = ref(false)
const destinationId = ref('')
/** La categoría de cada tipo: pasar a Transferir y volver no la pierde. */
const choices = ref<Partial<Record<MovementKind, { id: string; chosen: boolean }>>>({})
const when = ref<When>('today')
const picked = ref('')
const note = ref('')

const accounts = ref<Account[]>([])
const categories = ref<Category[]>([])
const recent = shallowRef<Movement[]>([])
/** Con qué historial se ordenan las categorías: no cambia con la hoja abierta. */
const orderBy = shallowRef<Movement[] | null>(null)
const loaded = ref(false)
const loadFailed = ref(false)
const busy = ref(false)
const error = ref('')
/** Lo guardado con «Y otro» desde que se abrió la hoja, para el aviso al cerrarla. */
const saved = ref<{ text: string; id: string }[]>([])
const justSaved = ref(false)
const amountInput = ref<InstanceType<typeof AmountField> | null>(null)

/** Datos congelados del primer intento: si la respuesta es dudosa se reintenta exactamente lo mismo. */
const attempt = ref<{ data: MovementChanges; operationId: string } | null>(null)
const locked = computed(() => busy.value || attempt.value !== null)
let operationId: string = crypto.randomUUID()
const abort = new AbortController()
onUnmounted(() => abort.abort())

const activeAccounts = computed(() => accounts.value.filter((a) => !a.archived_at))
const account = computed(() => activeAccounts.value.find((a) => a.id === accountId.value))
const currency = computed(() => account.value?.currency ?? props.workspace.base_currency)
const destinations = computed(() =>
  activeAccounts.value.filter(
    (a) => a.id !== accountId.value && a.currency === account.value?.currency,
  ),
)
const destination = computed(() => destinations.value.find((a) => a.id === destinationId.value))
const ranked = computed(() => rankCategories(categories.value, orderBy.value ?? [], kind.value))
const categoryId = computed(() => choices.value[kind.value]?.id ?? '')
const suggested = computed(() => !!categoryId.value && !choices.value[kind.value]?.chosen)
const minor = computed(() => typedMinor(amount.value))
/** Qué falta para poder guardar, tal como lo dice el botón. */
const missing = computed(() => {
  if (minor.value === null) return 'Escribe el importe'
  if (!account.value) return 'Elige una cuenta'
  if (when.value === 'other' && !picked.value) return 'Elige la fecha'
  if (kind.value === 'transfer') {
    if (!destinations.value.length) return 'Falta otra cuenta'
    return destination.value ? '' : 'Elige la cuenta de destino'
  }
  return ranked.value.some((c) => c.id === categoryId.value) ? '' : 'Elige una categoría'
})
const kindNames = { expense: 'gasto', income: 'ingreso', transfer: 'transferencia' }
const saveLabel = computed(() =>
  busy.value
    ? 'Guardando…'
    : attempt.value
      ? 'Reintentar'
      : loaded.value && missing.value
        ? missing.value
        : editing.value
          ? 'Guardar cambios'
          : `Guardar ${kindNames[kind.value]}`,
)
const ready = computed(() => loaded.value && !missing.value)
const missingAccount = computed(() => !!editing.value && loaded.value && !account.value)

/** Cómo quedará una cuenta con el importe escrito; nada si aún no hay o los saldos están ocultos. */
function previewOf(target: Account | undefined, out: boolean): AccountPreview | null {
  if (!target || minor.value === null || hidden.value) return null
  let before = BigInt(target.balance_minor)
  // Al corregir, el saldo ya cuenta con el movimiento tal como estaba.
  for (const entry of editing.value?.entries ?? [])
    if (entry.account_id === target.id) before -= BigInt(entry.amount_minor)
  const after = out ? before - minor.value : before + minor.value
  const text = formatAmount(after < 0n ? -after : after, target.currency)
  // Una tarjeta de crédito en negativo no está sin fondos: es lo que se debe.
  if (target.kind === 'credit' && after < 0n) return { text: `Deberás ${text}` }
  if (!out) return { text: `Tendrá ${after < 0n ? '−' : ''}${text}` }
  return after < 0n ? { text: `Faltan ${text}`, short: true } : { text: `Quedan ${text}` }
}
const sourcePreview = computed(() => previewOf(account.value, kind.value !== 'income'))
const targetPreview = computed(() => previewOf(destination.value, false))

/**
 * Lo escrito, para saber si al cerrar se perdería algo: al crear, el importe y la nota; al corregir,
 * cualquier dato. `untouched` es cómo estaba al abrir la hoja.
 */
const written = computed(() =>
  JSON.stringify(
    editing.value
      ? [
          amount.value,
          note.value.trim(),
          accountId.value,
          destinationId.value,
          categoryId.value,
          when.value,
          picked.value,
        ]
      : [amount.value, note.value.trim()],
  ),
)
const untouched = ref('')
const dirty = computed(() => written.value !== untouched.value)

// ------------------------------------------------------------------ abrir
/** Lo que ya se sabe al abrir, sin esperar al servidor. */
function start() {
  const source = ui.sheetMovement ?? ui.sheetTemplate
  const preset = ui.sheetPreset
  attempt.value = null
  operationId = crypto.randomUUID()
  error.value = ''
  busy.value = false
  saved.value = []
  justSaved.value = false
  choices.value = {}
  orderBy.value = loaded.value ? recent.value : null
  when.value = 'today'
  picked.value = toDateInput(new Date())
  kind.value = 'expense'
  amount.value = ''
  note.value = ''
  accountId.value = preset?.accountId ?? ''
  destinationId.value = preset?.destinationId ?? ''
  accountChosen.value = !!preset?.accountId
  if (preset) kind.value = preset.kind
  if (source && source.kind !== 'opening_balance') {
    const { source: from, target } = movementParts(source)
    kind.value = source.kind
    accountId.value = from.account_id
    accountChosen.value = true
    if (source.kind === 'transfer') destinationId.value = target.account_id
    else choices.value[source.kind] = { id: source.category_id ?? '', chosen: true }
    amount.value = typedFromMinor(BigInt(target.amount_minor))
    note.value = source.note
    if (editing.value) {
      const date = new Date(source.occurred_at)
      when.value = whenOf(date)
      picked.value = toDateInput(date)
    }
  }
  untouched.value = written.value
  if (loaded.value) settle()
  if (kind.value === 'transfer') void fetchNotes()
}

/** Con las cuentas y categorías a mano: lo que ya no está activo queda sin elegir. */
function settle() {
  const clean = !dirty.value
  if (!account.value) {
    accountId.value = ''
    accountChosen.value = false
  }
  for (const key of ['expense', 'income'] as const)
    if (
      choices.value[key] &&
      !categories.value.some((c) => !c.archived_at && c.id === choices.value[key]!.id)
    )
      delete choices.value[key]
  proposeAccount()
  checkDestination()
  proposeCategory()
  if (clean) untouched.value = written.value
}

async function load() {
  loadFailed.value = false
  const ws = props.workspace.id
  try {
    const [a, c, r] = await Promise.all([
      listAccounts(ws, abort.signal, 'all'),
      listCategories(ws, abort.signal, 'all'),
      // Del historial salen el orden de las categorías y lo que se propone; sin él, también se puede.
      listMovements(ws, { offset: 0, limit: 100 }, abort.signal).catch(() => null),
    ])
    accounts.value = a
    categories.value = c
    if (r) recent.value = r.items
    orderBy.value ??= recent.value
    guess = null
    loaded.value = true
    settle()
    if (kind.value !== 'transfer' && categoryId.value) void fetchNotes()
  } catch {
    // Con lo de la última vez a mano se puede seguir; el servidor valida al guardar.
    if (!abort.signal.aborted) loadFailed.value = !loaded.value
  }
}

watch(
  () => ui.sheetOpen,
  async (open) => {
    if (!open) return
    start()
    void load()
    await nextTick()
    focusAmount()
  },
)
function focusAmount() {
  amountInput.value?.focus()
}

// ------------------------------------------------------------------ lo que propone Pisto
/**
 * La cuenta que se suele usar con la categoría elegida (al menos dos veces y más de la mitad), o la de
 * siempre. Nunca cambia una que eligió la persona, ni de moneda: lo ya escrito pasaría a valer otra cosa.
 */
function proposeAccount() {
  if (editing.value || accountChosen.value) return
  const usual =
    activeAccounts.value.find((a) => a.id === lastAccount(props.workspace.id)) ??
    activeAccounts.value[0]
  const uses = new Map<string, number>()
  let total = 0
  if (kind.value !== 'transfer' && categoryId.value)
    for (const movement of recent.value) {
      if (
        movement.deleted_at ||
        movement.kind !== kind.value ||
        movement.category_id !== categoryId.value
      )
        continue
      const id = movement.entries[0]?.account_id
      if (!id) continue
      uses.set(id, (uses.get(id) ?? 0) + 1)
      total++
    }
  const favorite = activeAccounts.value.find((a) => {
    const count = uses.get(a.id) ?? 0
    return a.currency === usual?.currency && count >= 2 && count * 2 > total
  })
  accountId.value = (favorite ?? usual)?.id ?? ''
}
/** Solo se deja una cuenta de destino si vale; si no, no se propone otra salvo que sea la única. */
function checkDestination() {
  if (kind.value !== 'transfer' || destination.value) return
  destinationId.value = destinations.value.length === 1 ? destinations.value[0]!.id : ''
}
let guess: CategoryGuess | null = null
/** La categoría que parece por la nota («Burger King» → Comida rápida), si no se ha elegido una. */
function proposeCategory() {
  if (kind.value === 'transfer' || !loaded.value || choices.value[kind.value]?.chosen) return
  const text = note.value.trim()
  const id = text
    ? ((guess ??= new CategoryGuess(categories.value, recent.value)).guess(text, kind.value) ?? '')
    : ''
  if (id === categoryId.value) return
  choices.value[kind.value] = { id, chosen: false }
  proposeAccount()
}

const kindModel = computed({
  get: () => kind.value,
  set: (value) => {
    if (locked.value || editing.value) return
    kind.value = value
    justSaved.value = false
    proposeAccount()
    checkDestination()
    proposeCategory()
    void fetchNotes()
  },
})
const accountModel = computed({
  get: () => accountId.value,
  set: (id) => {
    accountId.value = id
    accountChosen.value = true
    error.value = ''
    checkDestination()
  },
})
const categoryModel = computed({
  get: () => categoryId.value,
  set: (id) => {
    choices.value[kind.value] = { id, chosen: true }
    justSaved.value = false
    error.value = ''
    proposeAccount()
    void fetchNotes()
  },
})

// ------------------------------------------------------------------ las notas de siempre
/** Lo que el servidor sugiere por «tipo|categoría», ya respondido. */
const serverNotes = ref<Record<string, string[]>>({})
const notesAsked = new Set<string>()
const notesKey = computed(
  () => `${kind.value}|${kind.value === 'transfer' ? '' : categoryId.value}`,
)
const noteChips = computed(() =>
  matchingNotes(
    mergeNotes(
      noteSuggestions(recent.value, kind.value, categoryId.value || null),
      serverNotes.value[notesKey.value],
    ),
    note.value,
  ),
)
async function fetchNotes() {
  const key = notesKey.value
  if ((kind.value !== 'transfer' && !categoryId.value) || notesAsked.has(key)) return
  notesAsked.add(key)
  try {
    const notes = await getNoteSuggestions(
      props.workspace.id,
      { kind: kind.value, categoryId: kind.value === 'transfer' ? undefined : categoryId.value },
      abort.signal,
    )
    serverNotes.value = { ...serverNotes.value, [key]: notes }
  } catch {
    notesAsked.delete(key) // Quedan las de los últimos movimientos; la próxima vez se reintenta.
  }
}
/** Un toque en una sugerencia la pone; otro sobre la misma la quita. */
function pickNote(text: string) {
  note.value = noteKey(text) === noteKey(note.value) ? '' : text
  proposeCategory()
}

function onAmount() {
  error.value = ''
  justSaved.value = false
}

// ------------------------------------------------------------------ una categoría nueva
const creating = ref(false)
const creatingBusy = ref(false)
const creatingError = ref('')
const creatingName = ref('')
/** Se pidió crearla y no llegó respuesta: solo se puede repetir lo mismo, que no la duplica. */
const creatingUnsure = ref(false)
let creatingOperation = ''
function openCreate(name: string) {
  // Se buscó en minúsculas («veterinario»), pero se llama «Veterinario».
  creatingName.value = name ? name[0]!.toUpperCase() + name.slice(1) : ''
  creatingError.value = ''
  creatingUnsure.value = false
  creatingOperation = crypto.randomUUID()
  creating.value = true
}
/** La nueva, o la archivada que ya se llamaba así: queda puesta en el movimiento. */
async function addCategory(run: () => Promise<Category>, restoring = false) {
  if (creatingBusy.value) return
  creatingBusy.value = true
  creatingError.value = ''
  try {
    const saved = await run()
    if (!restoring && needsIcon(saved))
      addReviewed('plainCategories', props.workspace.id, [saved.id])
    categories.value = [...categories.value.filter((c) => c.id !== saved.id), saved]
    guess = null
    creating.value = false
    if (saved.kind === kind.value) categoryModel.value = saved.id
    ui.notifyChanged()
  } catch (cause) {
    const rejected = wasRejected(cause)
    creatingUnsure.value = !restoring && maybeCreated(cause, creatingUnsure.value)
    creatingError.value = rejected
      ? (cause as Error).message
      : restoring
        ? 'No pudimos confirmarlo. Revisa tu conexión e inténtalo de nuevo.'
        : 'No sabemos si llegó a crearse. Si reintentas con los mismos datos, no se duplica.'
  } finally {
    creatingBusy.value = false
  }
}
const saveCategory = (data: CategoryDraft) =>
  addCategory(() =>
    createCategory(props.workspace.id, { ...data, operationId: creatingOperation }, abort.signal),
  )
const restoreCategory = (category: Category) =>
  addCategory(() => setCategoryArchived(props.workspace.id, category.id, false, abort.signal), true)

// ------------------------------------------------------------------ guardar
function build(): MovementChanges {
  const original = editing.value ? new Date(editing.value.occurred_at) : null
  return {
    kind: kind.value,
    accountId: accountId.value,
    ...(kind.value === 'transfer'
      ? { destinationAccountId: destinationId.value }
      : { categoryId: categoryId.value }),
    amountMinor: minor.value!.toString(),
    occurredAt: occurredAtFor(when.value, picked.value, original).toISOString(),
    note: note.value,
  }
}
/** «Gasto de L 150.00 en Efectivo», «Transferencia de L 500.00 a Ahorro». */
function summary() {
  const money = hidden.value ? '••••' : formatAmount(minor.value ?? 0n, currency.value)
  if (kind.value === 'transfer')
    return `Transferencia de ${money} a ${destination.value?.name ?? 'otra cuenta'}`
  const name = kind.value === 'income' ? 'Ingreso' : 'Gasto'
  return `${name} de ${money} en ${account.value?.name ?? 'tu cuenta'}`
}
/** Dice qué se guardó; si fue uno solo, se puede deshacer ahí mismo. */
function report() {
  const [first, ...rest] = saved.value
  if (!first) return
  if (rest.length) {
    toasts.info(`${saved.value.length} movimientos guardados`)
    return
  }
  const ws = props.workspace.id
  toasts.info(first.text, {
    actionLabel: 'Deshacer',
    onAction: () => {
      void cancelMovement(ws, first.id)
        .then(() => toasts.info('Movimiento anulado.'))
        .catch(() => toasts.error('No pudimos deshacerlo. Revisa la lista antes de reintentar.'))
        // Siempre: aunque no llegara la respuesta, pudo haberse anulado.
        .finally(() => ui.notifyChanged())
    },
  })
}

async function submit(another = false) {
  if (busy.value || (!ready.value && !attempt.value)) return
  error.value = ''
  try {
    attempt.value ??= { data: build(), operationId }
  } catch (cause) {
    error.value = cause instanceof Error ? cause.message : 'Revisa los datos del movimiento.'
    return
  }
  const { data } = attempt.value
  busy.value = true
  try {
    const result = editing.value
      ? await updateMovement(props.workspace.id, editing.value.id, data, abort.signal)
      : await createMovement(props.workspace.id, { ...data, operationId }, abort.signal)
    if (result.deleted_at) toasts.info('Este movimiento ya existe y está anulado.')
    else if (editing.value) toasts.info('Movimiento corregido.')
    else saved.value.push({ text: summary(), id: result.id })
    if (!editing.value) saveLastAccount(props.workspace.id, data.accountId)
    // Lo recién anotado ya cuenta: la próxima vez se vuelve a preguntar por las notas de la categoría.
    notesAsked.delete(notesKey.value)
    ui.notifyChanged()
    if (another && !editing.value) await startAnother()
    else {
      report()
      ui.closeMovementSheet()
    }
  } catch (cause) {
    if (abort.signal.aborted) return
    // Un rechazo definitivo (4xx, salvo conflicto) permite corregir y reintentar; ante la duda se
    // conservan los mismos datos y el mismo identificador, y la hoja se bloquea.
    const status = cause instanceof ApiError ? cause.status : 0
    const definitive = status >= 400 && status < 500 && status !== 409
    error.value =
      definitive || status === 409
        ? (cause as ApiError).message
        : 'No sabemos si llegó a guardarse. Si reintentas y ya estaba guardado, no se duplica.'
    if (definitive) attempt.value = null
  } finally {
    busy.value = false
  }
}

/** Tras «Y otro»: la hoja vacía, con la misma cuenta y el mismo día. */
async function startAnother() {
  if (categoryId.value) guess?.learn(kind.value, note.value, categoryId.value)
  attempt.value = null
  operationId = crypto.randomUUID()
  amount.value = ''
  note.value = ''
  choices.value = {}
  destinationId.value = ''
  checkDestination()
  justSaved.value = true
  untouched.value = written.value
  busy.value = false
  await nextTick()
  focusAmount()
}

function onInteractOutside(event: Event) {
  if (locked.value) event.preventDefault()
}
function onOpenAutoFocus(event: Event) {
  event.preventDefault()
  focusAmount()
}
/** Cierra la hoja; si hay algo que perder, o no se sabe si se guardó, pregunta antes. */
async function close(): Promise<boolean> {
  if (busy.value) return false
  const doubtful = attempt.value !== null
  if (
    (doubtful || dirty.value) &&
    !(await confirm({
      title: doubtful ? '¿Salir sin confirmar?' : '¿Salir sin guardar?',
      message: doubtful
        ? 'No sabemos si llegó a guardarse. Si sales, búscalo en Movimientos antes de volver a registrarlo.'
        : editing.value
          ? 'Se perderán los cambios que hiciste.'
          : saved.value.length
            ? 'Lo que ya se guardó se queda. Se perderá lo que llevas escrito.'
            : 'Se perderá lo que llevas escrito.',
      confirmLabel: doubtful ? 'Salir' : 'Descartar',
      cancelLabel: 'Seguir aquí',
      tone: 'danger',
    }))
  )
    return false
  report()
  ui.closeMovementSheet()
  return true
}
async function openBatch() {
  if (await close()) ui.batchOpen = true
}

const title = computed(() =>
  editing.value
    ? `Corregir ${kindNames[kind.value]}`
    : repeating.value
      ? 'Repetir movimiento'
      : 'Nuevo movimiento',
)
const kinds = [
  { value: 'expense', label: 'Gasto' },
  { value: 'income', label: 'Ingreso' },
  { value: 'transfer', label: 'Transferir' },
] as const
</script>

<template>
  <DialogRoot :open="ui.sheetOpen" @update:open="(open) => !open && void close()">
    <DialogPortal>
      <DialogOverlay class="overlay" />
      <DialogContent
        class="sheet sheet-side movement-sheet"
        :style="{ '--keyboard': `${keyboard}px` }"
        @interact-outside="onInteractOutside"
        @escape-key-down="onInteractOutside"
        @open-auto-focus="onOpenAutoFocus"
      >
        <header class="entry-head">
          <DialogTitle :class="editing ? 'sheet-title' : 'visually-hidden'">{{
            title
          }}</DialogTitle>
          <SegmentedControl
            v-if="!editing"
            v-model="kindModel"
            :options="kinds"
            label="Tipo de movimiento"
            name="kind"
            :disabled="locked"
          />
          <button
            v-if="!editing && !repeating"
            type="button"
            class="icon-button"
            aria-label="Anotar varios"
            title="Anotar varios"
            :disabled="busy"
            @click="openBatch"
          >
            <ListPlus :size="21" aria-hidden="true" />
          </button>
          <DialogClose class="icon-button" aria-label="Cerrar" :disabled="busy">
            <X :size="20" aria-hidden="true" />
          </DialogClose>
        </header>
        <DialogDescription class="visually-hidden">
          Tipo, importe, fecha, nota, cuenta y categoría del movimiento.
        </DialogDescription>

        <form class="entry-form" novalidate @submit.prevent="submit()">
          <div class="entry-body">
            <div class="entry-amount">
              <p class="entry-note" role="status">
                <Transition name="entry-saved">
                  <span v-if="justSaved" class="entry-saved">
                    {{ saved.length > 1 ? `${saved.length} guardados` : 'Guardado' }} ·
                    {{ saved[saved.length - 1]?.text }}
                  </span>
                  <span v-else-if="repeating" class="muted">Repetir movimiento</span>
                </Transition>
              </p>
              <AmountField
                id="movement-amount"
                ref="amountInput"
                v-model="amount"
                :currency="currency"
                :income="kind === 'income'"
                :disabled="locked"
                @update:model-value="onAmount"
              />
            </div>

            <div class="entry-pills">
              <DatePill v-model:when="when" v-model:picked="picked" :disabled="locked" />
              <NotePill
                id="movement-note"
                v-model="note"
                :disabled="locked"
                @update:model-value="proposeCategory"
              />
            </div>
            <div class="fold" :class="{ 'is-open': loaded && noteChips.length > 0 }">
              <div class="note-chips" role="group" aria-label="Notas que ya usaste">
                <button
                  v-for="text in noteChips"
                  :key="text"
                  type="button"
                  class="note-chip"
                  :class="{ 'is-selected': noteKey(text) === noteKey(note) }"
                  :aria-pressed="noteKey(text) === noteKey(note)"
                  :disabled="locked"
                  @click="pickNote(text)"
                >
                  {{ text }}
                </button>
              </div>
            </div>

            <p v-if="loadFailed" class="form-error" role="alert">
              No pudimos cargar tus cuentas y categorías.
              <button type="button" class="btn btn-ghost btn-small" @click="load">
                Reintentar
              </button>
            </p>
            <div v-else-if="!loaded" class="entry-wait" role="status" aria-label="Cargando">
              <span v-for="n in 3" :key="n" class="skeleton" style="height: 68px" />
              <span v-for="n in 10" :key="`t${n}`" class="skeleton entry-wait-tile" />
            </div>
            <p v-else-if="!activeAccounts.length" class="form-note">
              Necesitas una cuenta activa.
              <RouterLink to="/dashboard/accounts" @click="ui.closeMovementSheet()"
                >Crea una en Cuentas</RouterLink
              >
              para registrar tu movimiento.
            </p>
            <template v-else>
              <p v-if="missingAccount" class="form-error small" role="alert">
                La cuenta de este movimiento ya no está activa. Elige otra o restáurala desde
                Cuentas.
              </p>
              <div class="entry-block">
                <h3 v-if="kind === 'transfer'" class="group-label">Sale de</h3>
                <AccountCards
                  v-model="accountModel"
                  :accounts="activeAccounts"
                  :label="kind === 'income' ? '¿A qué cuenta entra?' : '¿De qué cuenta sale?'"
                  name="movement-account"
                  :preview="sourcePreview"
                  :hidden="hidden"
                  :disabled="locked"
                  @pick="accountChosen = true"
                />
              </div>
              <Transition name="entry-swap" mode="out-in">
                <div v-if="kind === 'transfer'" key="transfer" class="entry-block">
                  <h3 class="group-label">Va a</h3>
                  <p v-if="!destinations.length" class="muted">
                    Necesitas otra cuenta activa en {{ currency }} para hacer esta transferencia.
                  </p>
                  <AccountCards
                    v-else
                    v-model="destinationId"
                    :accounts="destinations"
                    label="¿A qué cuenta va?"
                    name="movement-destination"
                    :preview="targetPreview"
                    :hidden="hidden"
                    :disabled="locked"
                  />
                </div>
                <div v-else :key="kind" class="entry-block">
                  <p v-if="!ranked.length" class="muted">
                    Aún no tienes categorías de este tipo. Crea la primera para continuar.
                  </p>
                  <CategoryTiles
                    v-model="categoryModel"
                    :categories="ranked"
                    :suggested="suggested"
                    :disabled="locked"
                    @create="openCreate"
                  />
                </div>
              </Transition>
            </template>
          </div>

          <footer class="entry-foot">
            <p v-if="error" class="form-error small" role="alert">{{ error }}</p>
            <div class="entry-actions">
              <button
                v-if="!editing && !attempt"
                type="button"
                class="btn btn-outline"
                aria-label="Guardar y añadir otro"
                :disabled="busy || !ready"
                @click="submit(true)"
              >
                Y otro
              </button>
              <button
                type="submit"
                class="btn btn-primary"
                :disabled="busy || (!ready && !attempt)"
                :aria-busy="busy"
              >
                <span v-if="busy" class="spinner" aria-hidden="true" />
                {{ saveLabel }}
              </button>
            </div>
          </footer>
        </form>

        <CategorySheet
          v-if="creating"
          stacked
          fixed-kind
          :open="creating"
          :category="null"
          :initial-kind="kind === 'income' ? 'income' : 'expense'"
          :initial-name="creatingName"
          :existing="categories"
          :busy="creatingBusy"
          :unsure="creatingUnsure"
          :error="creatingError"
          @update:open="(open: boolean) => (creating = open)"
          @save="saveCategory"
          @restore="restoreCategory"
        />
      </DialogContent>
    </DialogPortal>
  </DialogRoot>
</template>
