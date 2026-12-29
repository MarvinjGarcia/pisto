<script setup lang="ts">
import { computed, defineAsyncComponent, onMounted, onUnmounted, ref, shallowRef, watch } from 'vue'
import { CheckCheck, MailCheck, X } from '@lucide/vue'
import {
  DialogClose,
  DialogContent,
  DialogDescription,
  DialogOverlay,
  DialogPortal,
  DialogRoot,
  DialogTitle,
} from 'reka-ui'
import PendingEditor from '../../../components/inbox/PendingEditor.vue'
import PendingRow from '../../../components/inbox/PendingRow.vue'
import EmptyState from '../../../components/ui/EmptyState.vue'
import { useHideBalances } from '../../../composables/useHideBalances'
import { useKeyboardInset } from '../../../composables/useKeyboardInset'
import { useMedia } from '../../../composables/useMedia'
import { listAccounts, type Account } from '../../../lib/accounts'
import { ApiError } from '../../../lib/api'
import { listCategories, type Category } from '../../../lib/categories'
import { CategoryGuess } from '../../../lib/categoryGuess'
import { dayLabel, formatTime } from '../../../lib/format'
import {
  confirmPending,
  discardPending,
  listNoticeKeys,
  providerName,
  restorePending,
  sourceOf,
  type PendingMovement,
} from '../../../lib/inbox'
import { rankCategories } from '../../../lib/movementForm'
import { formatAmount, typedMinor } from '../../../lib/money'
import {
  changeDraft,
  changesOf,
  draftFor,
  isRelated,
  missingOf,
  pendingDays,
  readyItems,
  type Drafts,
  type PendingDraft,
} from '../../../lib/pendingDraft'
import { listMovements, type Movement } from '../../../lib/transactions'
import { useInboxStore } from '../../../stores/inbox'
import { useToastStore } from '../../../stores/toasts'
import { useUiStore } from '../../../stores/ui'
import { useWorkspace } from '../workspace'

// «Por confirmar»: los avisos de los bancos que llegaron por correo. Cada uno se confirma (se vuelve un
// movimiento), se corrige o se descarta. Con ancho de sobra se revisan al lado de la lista, uno tras
// otro; en pantallas angostas, en una hoja.
const NoticeKeys = defineAsyncComponent(() => import('../../../components/inbox/NoticeKeys.vue'))

const workspace = useWorkspace()
const inbox = useInboxStore()
const toasts = useToastStore()
const ui = useUiStore()
const { hidden } = useHideBalances()
const keyboard = useKeyboardInset()
const wide = useMedia('(min-width: 1080px)')
const abort = new AbortController()

const canWrite = computed(() => ['owner', 'admin', 'member'].includes(workspace.value?.role ?? ''))
const accounts = shallowRef<Account[]>([])
const categories = shallowRef<Category[]>([])
const history = shallowRef<Movement[]>([])
const loaded = ref(false)
const loadError = ref('')
/** Sin saberlo no se insiste en conectar. */
const connected = ref(true)
const keysOpen = ref(false)
let guess = new CategoryGuess([])

/** Lo decidido de cada aviso: se conserva mientras se esté en la pantalla. */
const drafts = ref<Drafts>({})
watch(
  [() => inbox.items, loaded],
  () => {
    if (!loaded.value) return
    for (const item of inbox.items ?? []) {
      const known = drafts.value[item.id]
      if (known?.accountId) continue
      const fresh = draftFor(item, accounts.value, guess)
      // El servidor pudo aprender la cuenta de esa tarjeta desde entonces.
      if (known) known.accountId = fresh.accountId
      else drafts.value[item.id] = fresh
    }
  },
  { immediate: true },
)
const items = computed(() => (inbox.items ?? []).filter((item) => drafts.value[item.id]))
const days = computed(() => pendingDays(items.value, drafts.value))
/** En el orden en que se ven. */
const ordered = computed(() => days.value.flatMap((day) => day.items))
const waiting = computed(() => items.value.filter((i) => missingOf(drafts.value[i.id]!)).length)
const ready = computed(() =>
  readyItems(items.value, drafts.value).filter((item) => !busy.value.has(item.id)),
)
const accountById = computed(() => new Map(accounts.value.map((a) => [a.id, a])))
const categoryById = computed(() => new Map(categories.value.map((c) => [c.id, c])))

async function load() {
  const ws = workspace.value?.id
  if (!ws || !canWrite.value) return
  loadError.value = ''
  try {
    const [a, c, page] = await Promise.all([
      listAccounts(ws, abort.signal, 'active'),
      listCategories(ws, abort.signal, 'active'),
      // Del historial salen las sugerencias; sin él, se sugiere por el nombre.
      listMovements(ws, { offset: 0, limit: 100 }, abort.signal).catch(() => null),
      inbox.refresh(ws),
    ])
    accounts.value = a.filter((x) => !x.archived_at)
    categories.value = c.filter((x) => !x.archived_at)
    history.value = page?.items ?? []
    guess = new CategoryGuess(categories.value, history.value)
    loaded.value = true
  } catch (cause) {
    if (!abort.signal.aborted)
      loadError.value =
        cause instanceof ApiError
          ? cause.message
          : 'No pudimos cargar los avisos. Revisa tu conexión.'
  }
}
onMounted(() => {
  void load()
  if (workspace.value && canWrite.value)
    listNoticeKeys(workspace.value.id).then(
      (keys) => (connected.value = keys.length > 0),
      () => {},
    )
})
let gone = false
onUnmounted(() => {
  gone = true
  abort.abort()
})

// ------------------------------------------------------------------ el que se revisa
const openId = ref('')
/** Al lado de la lista siempre hay uno a la vista; en la hoja, solo el que se tocó. */
const current = computed(
  () =>
    items.value.find((item) => item.id === openId.value) ??
    (wide.value ? ordered.value[0] : undefined),
)
const panelTitle = ref<HTMLElement | null>(null)
const list = ref<HTMLElement | null>(null)
const error = ref('')
watch(
  () => current.value?.id,
  () => (error.value = ''),
)
const change = (item: PendingMovement, patch: Partial<PendingDraft>) => {
  error.value = ''
  changeDraft(item, patch, items.value, drafts.value, guess)
}
/** La fila a la que va el foco cuando se cierra la hoja de un aviso que ya no está. */
let nextRow = ''
function onCloseFocus(event: Event) {
  if (!nextRow) return
  event.preventDefault()
  list.value
    ?.querySelector<HTMLElement>(`[data-id="${nextRow}"] button`)
    ?.focus({ preventScroll: true })
  nextRow = ''
}
/** Saca un aviso de la lista y pasa al que ocupa su lugar. */
function leave(item: PendingMovement) {
  const at = ordered.value.findIndex((other) => other.id === item.id)
  const reviewing = current.value?.id === item.id
  const next = ordered.value[at + 1] ?? ordered.value[at - 1]
  inbox.remove(item.id)
  if (!reviewing) return
  nextRow = wide.value ? '' : (next?.id ?? '')
  openId.value = wide.value ? (next?.id ?? '') : ''
}
/** El foco no se pierde con el que se fue. No va al botón: un Enter de más confirmaría el siguiente. */
function onReviewShown() {
  if (document.activeElement === document.body) panelTitle.value?.focus({ preventScroll: true })
}

// ------------------------------------------------------------------ confirmar y descartar
const busy = ref(new Set<string>())
const progress = ref<{ done: number; total: number } | null>(null)
/** Hacia dónde sale el aviso: a la derecha si se guardó, a la izquierda si se descartó. */
const discarding = ref(false)
let lastToast = 0
/** Un aviso a la vez: al ir confirmando uno tras otro no se amontonan. */
function say(message: string, extra?: Parameters<typeof toasts.info>[1]) {
  toasts.dismiss(lastToast)
  lastToast = toasts.info(message, extra)
}
const elsewhere = (cause: unknown) => cause instanceof ApiError && cause.status === 409
function failure(cause: unknown, verb: string) {
  if (elsewhere(cause)) return 'Este aviso ya se atendió desde otro lado. Actualizamos la lista.'
  if (cause instanceof ApiError && cause.status)
    return `No pudimos ${verb} el aviso. ${cause.message}`
  return `No sabemos si se llegó a ${verb}. Puedes intentarlo otra vez${verb === 'confirmar' ? ': no se duplica' : ''}.`
}
/** Donde se está revisando; si el aviso ya no va a estar, aparte. */
function tell(cause: unknown, verb: string) {
  if (elsewhere(cause)) say(failure(cause, verb))
  else error.value = failure(cause, verb)
}
const waits = (item: PendingMovement) =>
  !busy.value.has(item.id) && items.value.some((other) => other.id === item.id)

async function save(ws: string, item: PendingMovement) {
  const data = drafts.value[item.id]!
  busy.value.add(item.id)
  try {
    await confirmPending(ws, item.id, changesOf(data))
    if (data.kind !== 'transfer') guess.learn(data.kind, data.note, data.categoryId)
    discarding.value = false
    leave(item)
    delete drafts.value[item.id]
  } finally {
    busy.value.delete(item.id)
  }
}
/** «Gasto de L 800.00 en Banco Atlántida». */
function summary(item: PendingMovement, data: PendingDraft) {
  const money = hidden.value ? '••••' : formatAmount(typedMinor(data.amount) ?? 0n, item.currency)
  const name = (id: string) => accountById.value.get(id)?.name ?? 'tu cuenta'
  if (data.kind === 'transfer') return `Transferencia de ${money} a ${name(data.destinationId)}`
  return `${data.kind === 'income' ? 'Ingreso' : 'Gasto'} de ${money} en ${name(data.accountId)}`
}
async function confirmOne(item: PendingMovement) {
  const ws = workspace.value?.id
  if (!ws || progress.value || !waits(item)) return
  const done = summary(item, drafts.value[item.id]!)
  error.value = ''
  try {
    await save(ws, item)
    say(done)
  } catch (cause) {
    tell(cause, 'confirmar')
  }
  ui.notifyChanged()
}
async function confirmReady() {
  const ws = workspace.value?.id
  const batch = ready.value
  if (!ws || !batch.length || progress.value) return
  progress.value = { done: 0, total: batch.length }
  let failed = ''
  try {
    for (const item of batch) {
      if (gone) break
      await save(ws, item)
      progress.value.done++
    }
  } catch (cause) {
    failed = failure(cause, 'confirmar')
  }
  const { done, total } = progress.value
  progress.value = null
  if (done === total) say(done === 1 ? '1 movimiento guardado' : `${done} movimientos guardados`)
  else
    toasts.error(`Se guardaron ${done} de ${total}. ${failed || 'Los demás siguen por confirmar.'}`)
  ui.notifyChanged()
}
async function discard(item: PendingMovement) {
  const ws = workspace.value?.id
  if (!ws || !waits(item)) return
  const index = (inbox.items ?? []).findIndex((other) => other.id === item.id)
  busy.value.add(item.id)
  try {
    await discardPending(ws, item.id)
    discarding.value = true
    const name = drafts.value[item.id]!.note.trim() || providerName(item)
    leave(item)
    say(`Descartaste «${name}».`, {
      actionLabel: 'Deshacer',
      onAction: () => void restore(ws, item, index),
    })
  } catch (cause) {
    tell(cause, 'descartar')
  } finally {
    busy.value.delete(item.id)
    ui.notifyChanged()
  }
}
async function restore(ws: string, item: PendingMovement, index: number) {
  try {
    await restorePending(ws, item.id)
    inbox.putBack(ws, item, index)
    openId.value = wide.value ? item.id : ''
  } catch (cause) {
    toasts.error(failure(cause, 'recuperar'))
  } finally {
    ui.notifyChanged()
  }
}

const readyLabel = computed(() =>
  progress.value
    ? `Guardando ${Math.min(progress.value.done + 1, progress.value.total)} de ${progress.value.total}…`
    : ready.value.length === 1
      ? 'Confirmar 1 listo'
      : `Confirmar ${ready.value.length} listos`,
)
/** Lo que se revisa. Al cerrarse la hoja se queda con lo último, para que no salga vacía. */
const review = computed<InstanceType<typeof PendingEditor>['$props'] | undefined>((before) => {
  const item = current.value
  const draft = item && drafts.value[item.id]
  if (!draft) return before
  return {
    item,
    draft,
    accounts: accounts.value.filter((a) => a.currency === item.currency),
    categories: rankCategories(categories.value, history.value, draft.kind),
    related: isRelated(item, items.value),
    hidden: hidden.value,
    busy: busy.value.has(item.id),
    error: error.value,
  }
})
const titleOf = (item: PendingMovement) => `Aviso de ${sourceOf(item)}`
const whenText = (item: PendingMovement) => {
  const date = new Date(item.occurred_at)
  return `${dayLabel(date)} · ${formatTime(date)}`
}
</script>

<template>
  <section
    class="page pending"
    :class="{ 'is-wide': wide && !!current, 'is-discarding': discarding }"
  >
    <header class="page-head pending-head">
      <div>
        <h1>Por confirmar</h1>
        <p class="muted">Lo que avisaron tus bancos por correo</p>
      </div>
      <button
        v-if="canWrite"
        type="button"
        class="btn btn-outline"
        aria-label="Avisos del banco"
        title="Avisos del banco"
        @click="keysOpen = true"
      >
        <MailCheck :size="19" aria-hidden="true" />
        <span>Avisos del banco</span>
      </button>
    </header>

    <EmptyState
      v-if="!canWrite"
      compact
      title="Aquí no puedes confirmar avisos"
      message="En este espacio solo tienes lectura. Confirmarlos le toca a quien puede registrar movimientos."
    />
    <div v-else-if="loadError" class="notice-error" role="alert">
      <p>{{ loadError }}</p>
      <button type="button" class="btn btn-outline btn-small" @click="load">Reintentar</button>
    </div>
    <div v-else-if="!loaded" class="skeleton-list" role="status" aria-label="Cargando avisos">
      <div v-for="n in 5" :key="n" class="skeleton-row" aria-hidden="true">
        <span class="skeleton" style="width: 40px; height: 40px" />
        <span class="skeleton-lines">
          <span class="skeleton" :style="{ width: `${120 + (n % 3) * 40}px`, height: '14px' }" />
          <span class="skeleton" :style="{ width: `${80 + (n % 2) * 40}px`, height: '10px' }" />
        </span>
        <span class="skeleton" style="width: 70px; height: 14px" />
      </div>
    </div>
    <EmptyState
      v-else-if="!items.length && connected"
      title="Nada por confirmar"
      message="Cuando llegue un aviso de tu banco aparecerá aquí para que lo confirmes."
    />
    <EmptyState
      v-else-if="!items.length"
      title="Conecta los avisos de tu banco"
      message="Tus compras y transferencias llegarán aquí solas, listas para confirmar con un toque."
    >
      <button type="button" class="btn btn-primary" @click="keysOpen = true">
        Conectar avisos
      </button>
    </EmptyState>

    <template v-else>
      <div ref="list" class="pending-list">
        <p class="small" :class="waiting ? 'pending-hint' : 'muted'" role="status">
          {{
            waiting === 0
              ? 'Elige uno para revisarlo o corregirlo.'
              : waiting === 1
                ? 'A 1 le falta la cuenta o la categoría.'
                : `A ${waiting} les falta la cuenta o la categoría.`
          }}
        </p>
        <TransitionGroup name="pending" tag="div" class="day-stack">
          <div v-for="group in days" :key="group.day.getTime()" class="pending-slot">
            <div class="day-group">
              <h2 class="day-head">{{ dayLabel(group.day) }}</h2>
              <TransitionGroup name="pending" tag="ul" class="movement-list">
                <li
                  v-for="item in group.items"
                  :key="item.id"
                  class="pending-slot"
                  :data-id="item.id"
                >
                  <PendingRow
                    :item="item"
                    :draft="drafts[item.id]!"
                    :account="accountById.get(drafts[item.id]!.accountId)"
                    :category="categoryById.get(drafts[item.id]!.categoryId)"
                    :related="isRelated(item, items)"
                    :busy="busy.has(item.id)"
                    :current="wide && item.id === current?.id"
                    @open="openId = item.id"
                  />
                </li>
              </TransitionGroup>
            </div>
          </div>
        </TransitionGroup>
        <Transition name="pending-ready">
          <div v-if="ready.length || progress" class="pending-ready">
            <button
              type="button"
              class="btn btn-primary btn-large"
              :disabled="!!progress"
              :aria-busy="!!progress"
              @click="confirmReady"
            >
              <span v-if="progress" class="spinner" aria-hidden="true" />
              <CheckCheck v-else :size="20" aria-hidden="true" />
              {{ readyLabel }}
            </button>
          </div>
        </Transition>
      </div>

      <aside v-if="wide && current && review" class="pending-panel" aria-label="Revisar aviso">
        <Transition name="pending-panel" mode="out-in" @enter="onReviewShown">
          <div :key="review.item.id" class="pending-review">
            <header class="entry-head">
              <div>
                <h2 ref="panelTitle" class="sheet-title" tabindex="-1">
                  {{ titleOf(review.item) }}
                </h2>
                <p class="muted small">{{ whenText(review.item) }}</p>
              </div>
            </header>
            <PendingEditor
              v-bind="review"
              @change="(patch) => change(review!.item, patch)"
              @confirm="confirmOne(review!.item)"
              @discard="discard(review!.item)"
            />
          </div>
        </Transition>
      </aside>
      <DialogRoot
        v-else-if="!wide"
        :open="!!current"
        @update:open="(open) => !open && (openId = '')"
      >
        <DialogPortal>
          <DialogOverlay class="overlay" />
          <DialogContent
            class="sheet sheet-side movement-sheet"
            :style="{ '--keyboard': `${keyboard}px` }"
            @close-auto-focus="onCloseFocus"
          >
            <template v-if="review">
              <header class="entry-head">
                <div>
                  <DialogTitle class="sheet-title">{{ titleOf(review.item) }}</DialogTitle>
                  <DialogDescription class="muted small">{{
                    whenText(review.item)
                  }}</DialogDescription>
                </div>
                <DialogClose class="icon-button" aria-label="Cerrar">
                  <X :size="20" aria-hidden="true" />
                </DialogClose>
              </header>
              <PendingEditor
                :key="review.item.id"
                v-bind="review"
                @change="(patch) => change(review!.item, patch)"
                @confirm="confirmOne(review!.item)"
                @discard="discard(review!.item)"
              />
            </template>
          </DialogContent>
        </DialogPortal>
      </DialogRoot>
    </template>

    <NoticeKeys
      v-if="keysOpen && workspace"
      :workspace-id="workspace.id"
      @close="keysOpen = false"
      @keys="(count: number) => (connected = count > 0)"
    />
  </section>
</template>
