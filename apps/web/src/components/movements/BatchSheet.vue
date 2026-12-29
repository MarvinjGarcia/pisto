<script setup lang="ts">
import { computed, nextTick, onMounted, onUnmounted, ref } from 'vue'
import { Check, ChevronDown, Trash2, X } from '@lucide/vue'
import {
  DialogClose,
  DialogContent,
  DialogDescription,
  DialogOverlay,
  DialogPortal,
  DialogRoot,
  DialogTitle,
} from 'reka-ui'
import { useHideBalances } from '../../composables/useHideBalances'
import { useKeyboardInset } from '../../composables/useKeyboardInset'
import { prefersReducedMotion } from '../../composables/useCountUp'
import { listAccounts, type Account } from '../../lib/accounts'
import { readAmount } from '../../lib/amountInput'
import { ApiError } from '../../lib/api'
import { parseBatch, understood } from '../../lib/batchParser'
import { listCategories, type Category } from '../../lib/categories'
import { CategoryGuess } from '../../lib/categoryGuess'
import { apiDate, formatDay, parseApiDay, startOfDay } from '../../lib/format'
import { rankCategories, whenOf } from '../../lib/movementForm'
import { formatAmount, formatTypedAmount, typedFromMinor, typedMinor } from '../../lib/money'
import { noteKey } from '../../lib/noteSuggestions'
import { createMovement, listMovements, type Movement } from '../../lib/transactions'
import { lastAccount, saveLastAccount } from '../../lib/wallet'
import { useConfirm } from '../../stores/confirm'
import { useToastStore } from '../../stores/toasts'
import { useUiStore } from '../../stores/ui'
import CategoryDot from '../CategoryDot.vue'
import SegmentedControl from '../ui/SegmentedControl.vue'
import AccountCards from './AccountCards.vue'
import CategoryTiles from './CategoryTiles.vue'

// «Anotar varios»: se escribe una lista («150 almuerzo», «800 gasolina ayer»), Pisto la entiende, se
// revisa y se guarda. Van de uno en uno, cada uno con su identificador: si algo falla a medias, lo
// guardado se queda y solo se reintenta lo que falta, sin duplicar.
const props = defineProps<{ workspace: { id: string; base_currency: string } }>()
const ui = useUiStore()
const toasts = useToastStore()
const confirm = useConfirm()
const { hidden } = useHideBalances()
const keyboard = useKeyboardInset()
const abort = new AbortController()

interface Item {
  id: string
  kind: 'expense' | 'income'
  amountMinor: bigint
  day: Date
  note: string
  categoryId: string
  /** La categoría la propuso Pisto. */
  guessed: boolean
  /** Su lugar en la lista: da la hora, para que queden en el orden en que se escribieron. */
  order: number
  /** En qué renglón del texto está; −1 si ya no está en él. */
  line: number
  source: string
  saved: boolean
}

const accounts = ref<Account[]>([])
const categories = ref<Category[]>([])
const history = ref<Movement[]>([])
const accountId = ref('')
const loaded = ref(false)
const loadFailed = ref(false)
const text = ref('')
const phase = ref<'write' | 'review'>('write')
const items = ref<Item[]>([])
const unclear = ref<string[]>([])
const saving = ref(false)
const currentId = ref('')
const editingId = ref('')
const error = ref('')
const area = ref<HTMLTextAreaElement | null>(null)
let guess: CategoryGuess | null = null
/** Los renglones de lo que se quitó al revisar: al volver a escribir salen del texto. */
const dropped = new Set<number>()

const account = computed(() => accounts.value.find((a) => a.id === accountId.value))
const currency = computed(() => account.value?.currency ?? props.workspace.base_currency)
const lines = computed(() => parseBatch(text.value))
const clear = computed(() => lines.value.filter(understood))
const pending = computed(() => items.value.filter((item) => !item.saved))
const savedCount = computed(() => items.value.length - pending.value.length)
const categoryById = computed(() => new Map(categories.value.map((c) => [c.id, c])))
const withoutCategory = computed(() =>
  pending.value.filter((item) => categoryById.value.get(item.categoryId)?.kind !== item.kind),
)
const net = computed(() =>
  items.value.reduce(
    (sum, item) => sum + (item.kind === 'income' ? item.amountMinor : -item.amountMinor),
    0n,
  ),
)
const dirty = computed(() =>
  phase.value === 'write' ? !!text.value.trim() : pending.value.length > 0,
)

async function load() {
  loadFailed.value = false
  const ws = props.workspace.id
  try {
    const [a, c, page] = await Promise.all([
      listAccounts(ws, abort.signal, 'active'),
      listCategories(ws, abort.signal, 'active'),
      listMovements(ws, { offset: 0, limit: 100 }, abort.signal).catch(() => null),
    ])
    accounts.value = a.filter((x) => !x.archived_at)
    categories.value = c.filter((x) => !x.archived_at)
    history.value = page?.items ?? []
    guess = new CategoryGuess(categories.value, history.value)
    const last = lastAccount(ws)
    accountId.value = accounts.value.some((x) => x.id === last)
      ? last
      : (accounts.value[0]?.id ?? '')
    loaded.value = true
    await nextTick()
    area.value?.focus()
  } catch {
    if (!abort.signal.aborted) loadFailed.value = true
  }
}
onMounted(() => void load())
onUnmounted(() => abort.abort())

// ------------------------------------------------------------------ del texto a la lista
function review() {
  if (!clear.value.length || !guess) return
  // Lo ya guardado se queda en la lista. Lo que sigue escrito igual conserva lo que se le corrigió y,
  // sobre todo, su operación: si el intento de antes llegó al servidor, no se duplica.
  const key = (source: string, day: Date) => `${source}|${day.getTime()}`
  const before = new Map<string, Item[]>()
  for (const item of pending.value) {
    const list = before.get(item.source) ?? []
    list.push(item)
    before.set(item.source, list)
  }
  const next = items.value.reduce((n, item) => Math.max(n, item.order + 1), 0)
  items.value = [
    ...items.value.filter((item) => item.saved),
    ...clear.value.map((line, index): Item => {
      const source = key(line.source, line.day)
      const same = before.get(source)?.shift()
      if (same) return { ...same, order: next + index, line: line.line }
      const kind = line.income ? 'income' : 'expense'
      const categoryId = guess!.guess(line.note, kind) ?? ''
      return {
        id: crypto.randomUUID(),
        kind,
        amountMinor: line.amountMinor!,
        day: line.day,
        note: line.note,
        categoryId,
        guessed: !!categoryId,
        order: next + index,
        line: line.line,
        source,
        saved: false,
      }
    }),
  ]
  unclear.value = lines.value.filter((line) => !understood(line)).map((line) => line.source)
  dropped.clear()
  error.value = ''
  editingId.value = ''
  phase.value = 'review'
}
async function backToWrite() {
  // Lo que ya se guardó (o se quitó) sale del texto: si no, al revisarlo de nuevo se guardaría otra vez.
  const gone = new Set([...dropped, ...items.value.filter((i) => i.saved).map((i) => i.line)])
  if (gone.size)
    text.value = text.value
      .split(/\r?\n/)
      .filter((_, index) => !gone.has(index))
      .join('\n')
  for (const item of items.value) if (item.saved) item.line = -1
  dropped.clear()
  phase.value = 'write'
  error.value = ''
  await nextTick()
  area.value?.focus()
}

// ------------------------------------------------------------------ corregir uno
const rankedFor = (kind: string) => rankCategories(categories.value, history.value, kind)
const typed = ref('')
function toggleEdit(item: Item) {
  if (saving.value || item.saved) return
  editingId.value = editingId.value === item.id ? '' : item.id
  typed.value = typedFromMinor(item.amountMinor)
}
function onAmount(event: Event, item: Item) {
  const input = event.target as HTMLInputElement
  const data = (event as InputEvent).data ?? null
  const next = readAmount(input.value, input.selectionStart ?? input.value.length, data)
  typed.value = next.typed
  input.value = next.text
  input.setSelectionRange?.(next.caret, next.caret)
  // A medio escribir se conserva el último importe válido.
  item.amountMinor = typedMinor(next.typed) ?? item.amountMinor
}
function setKind(item: Item, kind: 'expense' | 'income') {
  item.kind = kind
  item.categoryId = guess?.guess(item.note, kind) ?? ''
  item.guessed = !!item.categoryId
}
/** Los demás con la misma nota y sin categoría elegida a mano la toman también. */
function setCategory(item: Item, id: string) {
  const alike = noteKey(item.note)
  for (const other of pending.value)
    if (
      other === item ||
      (alike &&
        other.kind === item.kind &&
        noteKey(other.note) === alike &&
        (other.guessed || !other.categoryId))
    ) {
      other.categoryId = id
      other.guessed = false
    }
}
function setDay(item: Item, value: string) {
  if (value) item.day = parseApiDay(value)
}
function remove(item: Item) {
  items.value = items.value.filter((other) => other.id !== item.id)
  dropped.add(item.line)
  if (!items.value.length) void backToWrite()
}

// ------------------------------------------------------------------ guardar
/**
 * La hora de cada uno: hoy, la de ahora (unos segundos antes por cada uno que viene detrás); otro día,
 * el mediodía más su orden.
 */
function occurredAt(item: Item) {
  const now = new Date()
  if (item.day.getTime() === startOfDay(now).getTime()) {
    const last = items.value.reduce((n, other) => Math.max(n, other.order), 0)
    return new Date(now.getTime() - (last + 1 - item.order) * 1000)
  }
  const { day } = item
  return new Date(day.getFullYear(), day.getMonth(), day.getDate(), 12, 0, item.order)
}
async function save() {
  if (saving.value || !account.value) return
  const lacking = withoutCategory.value[0]
  if (lacking) {
    // Lleva a lo que falta en vez de solo decirlo.
    if (editingId.value !== lacking.id) toggleEdit(lacking)
    await nextTick()
    document.getElementById(`batch-${lacking.id}`)?.scrollIntoView?.({
      block: 'center',
      behavior: prefersReducedMotion() ? 'auto' : 'smooth',
    })
    return
  }
  saving.value = true
  editingId.value = ''
  error.value = ''
  try {
    for (const item of pending.value) {
      currentId.value = item.id
      await createMovement(
        props.workspace.id,
        {
          kind: item.kind,
          accountId: account.value.id,
          categoryId: item.categoryId,
          amountMinor: item.amountMinor.toString(),
          occurredAt: occurredAt(item).toISOString(),
          note: item.note,
          operationId: item.id,
        },
        abort.signal,
      )
      item.saved = true
    }
    saveLastAccount(props.workspace.id, account.value.id)
    ui.notifyChanged()
    // Un momento para ver la última palomita antes de cerrar.
    if (!prefersReducedMotion()) await new Promise((resolve) => setTimeout(resolve, 450))
    finish()
  } catch (cause) {
    if (abort.signal.aborted) return
    if (savedCount.value) ui.notifyChanged()
    const reason = cause instanceof ApiError ? cause.message.replace(/[.\s]*$/, '') : ''
    error.value = `${reason || 'No pudimos guardar todos'}. Lo guardado se queda. Reintenta lo que falta.`
  } finally {
    saving.value = false
    currentId.value = ''
  }
}
function finish() {
  const count = savedCount.value
  if (count) toasts.info(count === 1 ? '1 movimiento guardado' : `${count} movimientos guardados`)
  ui.batchOpen = false
}
async function close() {
  if (saving.value) return
  if (
    dirty.value &&
    !(await confirm({
      title: '¿Salir sin guardar?',
      message: savedCount.value
        ? 'Lo que ya se guardó se queda. Se perderá lo que falta.'
        : 'Se perderá lo que llevas escrito.',
      confirmLabel: 'Descartar',
      cancelLabel: 'Seguir aquí',
      tone: 'danger',
    }))
  )
    return
  finish()
}

const dayText = (day: Date) => {
  const when = whenOf(day)
  return when === 'today' ? 'Hoy' : when === 'yesterday' ? 'Ayer' : formatDay(day)
}
const plural = (count: number, one: string, many: string) => `${count} ${count === 1 ? one : many}`
const saveLabel = computed(() => {
  if (saving.value) return `Guardando ${savedCount.value + 1} de ${items.value.length}…`
  if (withoutCategory.value.length)
    return `Elegir ${plural(withoutCategory.value.length, 'categoría', 'categorías')}`
  return savedCount.value
    ? `Reintentar (${pending.value.length})`
    : `Guardar ${plural(pending.value.length, 'movimiento', 'movimientos')}`
})
const examples = [
  ['150 almuerzo', 'un gasto de hoy'],
  ['800 gasolina ayer', 'la fecha va donde quieras: ayer, lunes, 15/12'],
  ['+12000 sueldo', 'con «+» es un ingreso'],
] as const
const kinds = [
  { value: 'expense', label: 'Gasto' },
  { value: 'income', label: 'Ingreso' },
] as const
</script>

<template>
  <DialogRoot open @update:open="(open) => !open && void close()">
    <DialogPortal>
      <DialogOverlay class="overlay" />
      <DialogContent
        class="sheet sheet-side movement-sheet"
        :style="{ '--keyboard': `${keyboard}px` }"
        @interact-outside="(event) => (saving || dirty) && event.preventDefault()"
      >
        <header class="entry-head">
          <DialogTitle class="sheet-title">Anotar varios</DialogTitle>
          <DialogClose class="icon-button" aria-label="Cerrar" :disabled="saving">
            <X :size="20" aria-hidden="true" />
          </DialogClose>
        </header>
        <DialogDescription class="visually-hidden">
          Escribe varios movimientos, uno por línea, revísalos y guárdalos.
        </DialogDescription>

        <form class="entry-form" novalidate @submit.prevent="phase === 'write' ? review() : save()">
          <div class="entry-body">
            <p v-if="loadFailed" class="form-error" role="alert">
              No pudimos cargar tus cuentas y categorías.
              <button type="button" class="btn btn-ghost btn-small" @click="load">
                Reintentar
              </button>
            </p>
            <div v-else-if="!loaded" class="skeleton-stack" role="status" aria-label="Cargando">
              <span class="skeleton" style="height: 180px" />
              <span class="skeleton" style="height: 68px" />
            </div>
            <p v-else-if="!accounts.length" class="form-note">
              Necesitas una cuenta activa. Crea una en Cuentas para registrar tus movimientos.
            </p>
            <template v-else-if="phase === 'write'">
              <label class="field">
                <span>Uno por línea, con el importe y en qué fue</span>
                <textarea
                  ref="area"
                  v-model="text"
                  class="batch-text"
                  rows="8"
                  :placeholder="'150 almuerzo\n800 gasolina ayer\n+12000 sueldo'"
                  autocomplete="off"
                  spellcheck="false"
                  @keydown.ctrl.enter.prevent="review"
                  @keydown.meta.enter.prevent="review"
                />
              </label>
              <p class="batch-count" role="status">
                <template v-if="clear.length">
                  Entendí {{ plural(clear.length, 'movimiento', 'movimientos') }}
                </template>
                <template v-else-if="text.trim()">Falta el importe en lo que escribiste.</template>
              </p>
              <ul v-if="!text.trim()" class="batch-examples" aria-label="Así lo entiende">
                <li v-for="[line, meaning] in examples" :key="line">
                  <code>{{ line }}</code> <span class="muted small">{{ meaning }}</span>
                </li>
              </ul>
              <div class="entry-block">
                <h3 class="group-label">Todos en</h3>
                <AccountCards
                  v-model="accountId"
                  :accounts="accounts"
                  label="¿De qué cuenta?"
                  name="batch-account"
                  :hidden="hidden"
                />
              </div>
            </template>

            <template v-else>
              <p class="muted small" role="status">
                {{
                  withoutCategory.length
                    ? `Falta la categoría de ${withoutCategory.length}. Toca para elegirla.`
                    : 'Toca uno para corregirlo.'
                }}
              </p>
              <ul class="batch-list">
                <li
                  v-for="item in items"
                  :id="`batch-${item.id}`"
                  :key="item.id"
                  :class="{ 'is-saved': item.saved, 'is-open': editingId === item.id }"
                >
                  <button
                    type="button"
                    class="movement-row"
                    :disabled="saving || item.saved"
                    :aria-expanded="editingId === item.id"
                    @click="toggleEdit(item)"
                  >
                    <CategoryDot
                      :icon="categoryById.get(item.categoryId)?.icon"
                      :color="categoryById.get(item.categoryId)?.color"
                      :name="categoryById.get(item.categoryId)?.name"
                    />
                    <span class="movement-text">
                      <span class="movement-title">{{
                        item.note || categoryById.get(item.categoryId)?.name || 'Sin nota'
                      }}</span>
                      <span
                        class="movement-sub"
                        :class="{ 'is-missing': !categoryById.has(item.categoryId) }"
                      >
                        {{ categoryById.get(item.categoryId)?.name ?? 'Elige la categoría'
                        }}{{ item.guessed ? ' · sugerida' : '' }}
                      </span>
                    </span>
                    <span class="movement-side">
                      <span
                        class="movement-amount tabular"
                        :class="{ 'is-income': item.kind === 'income' }"
                        >{{ item.kind === 'income' ? '+' : '−'
                        }}{{ formatAmount(item.amountMinor, currency) }}</span
                      >
                      <span class="movement-sub">{{ dayText(item.day) }}</span>
                    </span>
                    <span class="batch-state" aria-hidden="true">
                      <span v-if="currentId === item.id" class="spinner" />
                      <Check v-else-if="item.saved" :size="18" class="batch-check" />
                      <ChevronDown
                        v-else
                        :size="18"
                        class="row-chevron"
                        :class="{ 'is-open': editingId === item.id }"
                      />
                    </span>
                    <span v-if="item.saved" class="visually-hidden">Guardado</span>
                  </button>
                  <div class="fold" :class="{ 'is-open': editingId === item.id }">
                    <div class="batch-editor">
                      <template v-if="editingId === item.id">
                        <SegmentedControl
                          :model-value="item.kind"
                          :options="kinds"
                          label="Tipo"
                          :name="`batch-kind-${item.id}`"
                          @update:model-value="(kind) => setKind(item, kind)"
                        />
                        <div class="field-grid">
                          <label class="field">
                            <span>Importe</span>
                            <input
                              type="text"
                              inputmode="decimal"
                              autocomplete="off"
                              :value="formatTypedAmount(typed)"
                              @input="(event) => onAmount(event, item)"
                            />
                          </label>
                          <label class="field">
                            <span>Fecha</span>
                            <input
                              type="date"
                              :value="apiDate(item.day)"
                              @change="
                                (event) => setDay(item, (event.target as HTMLInputElement).value)
                              "
                            />
                          </label>
                        </div>
                        <label class="field">
                          <span>Nota</span>
                          <input v-model="item.note" type="text" maxlength="1000" />
                        </label>
                        <CategoryTiles
                          :model-value="item.categoryId"
                          :categories="rankedFor(item.kind)"
                          :suggested="item.guessed"
                          without-new
                          @update:model-value="(id) => setCategory(item, id)"
                        />
                        <div class="batch-editor-foot">
                          <button
                            type="button"
                            class="btn btn-ghost btn-small is-danger"
                            @click="remove(item)"
                          >
                            <Trash2 :size="16" aria-hidden="true" /> Quitar
                          </button>
                          <button
                            type="button"
                            class="btn btn-outline btn-small"
                            @click="editingId = ''"
                          >
                            Listo
                          </button>
                        </div>
                      </template>
                    </div>
                  </div>
                </li>
              </ul>
              <p class="batch-total">
                <span class="muted">En {{ account?.name }}</span>
                <strong class="tabular">{{ formatAmount(net, currency, { signed: true }) }}</strong>
              </p>
              <div v-if="unclear.length" class="form-note small">
                <p>
                  {{
                    unclear.length === 1
                      ? 'Esta línea no tiene importe y no se guardará:'
                      : `Estas ${unclear.length} líneas no tienen importe y no se guardarán:`
                  }}
                </p>
                <p v-for="line in unclear" :key="line">«{{ line }}»</p>
              </div>
            </template>
          </div>

          <footer v-if="loaded && accounts.length" class="entry-foot">
            <p v-if="error" class="form-error small" role="alert">{{ error }}</p>
            <div class="entry-actions">
              <button
                v-if="phase === 'review'"
                type="button"
                class="btn btn-outline"
                :disabled="saving"
                @click="backToWrite"
              >
                Volver a escribir
              </button>
              <button
                type="submit"
                class="btn btn-primary"
                :disabled="saving || (phase === 'write' ? !clear.length : !pending.length)"
                :aria-busy="saving"
              >
                {{
                  phase === 'review'
                    ? saveLabel
                    : clear.length
                      ? `Revisar ${plural(clear.length, 'movimiento', 'movimientos')}`
                      : 'Revisar'
                }}
              </button>
            </div>
          </footer>
        </form>
      </DialogContent>
    </DialogPortal>
  </DialogRoot>
</template>
