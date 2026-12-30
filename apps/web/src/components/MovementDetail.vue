<script setup lang="ts">
import { computed, ref, toRef, watch } from 'vue'
import { ArrowLeftRight, ChevronRight, Flag, Repeat2, Scale, X } from '@lucide/vue'
import {
  DialogClose,
  DialogContent,
  DialogDescription,
  DialogOverlay,
  DialogPortal,
  DialogRoot,
  DialogTitle,
} from 'reka-ui'
import { useCountUp } from '../composables/useCountUp'
import { useHideBalances } from '../composables/useHideBalances'
import type { Account } from '../lib/accounts'
import { categoryIcon } from '../lib/categoryIcons'
import { formatDateTime } from '../lib/format'
import { logoColors, merchantOf, merchantOfCategory } from '../lib/merchants'
import { formatAmount } from '../lib/money'
import {
  isBalanceAdjustment,
  movementAmount,
  movementTitle,
  transferEnds,
} from '../lib/movementView'
import {
  getMovementRevisions,
  movementKinds,
  type Movement,
  type MovementRevision,
} from '../lib/transactions'
import type { Category } from '../lib/categories'
import AccountMark from './AccountMark.vue'
import MerchantLogo from './MerchantLogo.vue'

/** Lo que se toca en el recibo para ver solo sus movimientos. */
export type ReceiptFilter = { accountId: string } | { categoryId: string; kind: string }

const props = defineProps<{
  movement: Movement | null
  category?: Category
  accounts?: Map<string, Account>
  canWrite: boolean
  workspaceId: string
  busy?: boolean
}>()
const emit = defineEmits<{
  close: []
  correct: []
  repeat: []
  cancel: []
  restore: []
  filter: [filter: ReceiptFilter]
}>()

const revisions = ref<MovementRevision[] | null>(null)
const revisionError = ref('')
const loadingRevisions = ref(false)
watch(
  () => props.movement?.id,
  () => {
    revisions.value = null
    revisionError.value = ''
  },
)

const editable = computed(
  () => props.canWrite && !!props.movement && props.movement.kind !== 'opening_balance',
)
const cancelled = computed(() => !!props.movement?.deleted_at)
const adjustment = computed(() => !!props.movement && isBalanceAdjustment(props.movement))
/** Lo que no lleva categoría: transferencias, saldos iniciales y ajustes. */
const symbol = computed(() =>
  props.movement?.kind === 'transfer'
    ? ArrowLeftRight
    : props.movement?.kind === 'opening_balance'
      ? Flag
      : adjustment.value
        ? Scale
        : null,
)
const merchant = computed(() =>
  symbol.value ? null : (merchantOf(props.movement?.note) ?? merchantOfCategory(props.category)),
)
const logo = computed(() => merchant.value?.logo)
const icon = computed(
  () => symbol.value ?? categoryIcon(merchant.value?.icon ?? props.category?.icon).component,
)
const color = computed(() => props.category?.color ?? undefined)

// El importe «cuenta» al abrirse; el lector de pantalla oye el definitivo.
const main = computed(() => {
  const movement = props.movement
  if (!movement?.entries.length) return null
  const entry = transferEnds(movement)?.to ?? movement.entries[0]!
  return { minor: BigInt(entry.amount_minor), currency: entry.currency }
})
const { amountsHidden } = useHideBalances()
const counting = useCountUp(
  computed(() => main.value?.minor ?? 0n),
  { restart: computed(() => props.movement?.id), duration: 620 },
)
const shownAmount = computed(() =>
  amountsHidden.value
    ? '••••'
    : main.value
      ? formatAmount(counting.value, main.value.currency, {
          signed: props.movement?.kind !== 'transfer',
        })
      : '',
)

const lines = computed(() => {
  const movement = props.movement
  if (!movement) return []
  const ends = transferEnds(movement)
  return ends
    ? [
        { label: 'Origen', entry: ends.from },
        { label: 'Destino', entry: ends.to },
      ]
    : movement.entries.slice(0, 1).map((entry) => ({ label: 'Cuenta', entry }))
})
/** La nota solo se repite si no es ya el título. */
const note = computed(() => {
  const text = props.movement?.note.trim() ?? ''
  return props.movement && text !== movementTitle(props.movement) ? text : ''
})

async function showRevisions() {
  if (!props.movement || loadingRevisions.value) return
  if (revisions.value) {
    revisions.value = null
    return
  }
  loadingRevisions.value = true
  revisionError.value = ''
  try {
    revisions.value = await getMovementRevisions(props.workspaceId, props.movement.id)
  } catch (cause) {
    revisionError.value =
      cause instanceof Error ? cause.message : 'No pudimos cargar el historial de cambios.'
  } finally {
    loadingRevisions.value = false
  }
}
const revisionLabel = (action: MovementRevision['action']) =>
  ({ cancel: 'Anulación', restore: 'Restauración', edit: 'Corrección' })[action]
const revisionAmounts = (revision: MovementRevision) =>
  amountsHidden.value
    ? '••••'
    : revision.snapshot.entries.map((e) => formatAmount(e.amount_minor, e.currency)).join(' · ')
const spoken = toRef(() =>
  amountsHidden.value ? 'Importe oculto' : props.movement ? movementAmount(props.movement) : '',
)
</script>

<template>
  <DialogRoot :open="!!movement" @update:open="(open) => !open && emit('close')">
    <DialogPortal>
      <DialogOverlay class="overlay" />
      <DialogContent v-if="movement" class="sheet sheet-side receipt">
        <header
          class="receipt-head"
          :class="{ merchant: logo }"
          :style="logo ? logoColors(logo) : { '--dot': color }"
        >
          <DialogClose class="icon-button receipt-close" aria-label="Cerrar">
            <X :size="20" aria-hidden="true" />
          </DialogClose>
          <span class="receipt-icon" aria-hidden="true">
            <MerchantLogo v-if="merchant && logo" :id="merchant.id" :size="56" />
            <component :is="icon" v-else :size="28" />
          </span>
          <p
            class="receipt-amount tabular"
            :class="{
              'is-cancelled': cancelled,
              'is-income': movement.kind === 'income' && !cancelled && !amountsHidden,
            }"
          >
            <span class="visually-hidden">{{ spoken }}</span>
            <span aria-hidden="true">{{ shownAmount }}</span>
          </p>
          <DialogTitle class="receipt-title">{{ movementTitle(movement) }}</DialogTitle>
          <DialogDescription class="visually-hidden">
            Datos del movimiento y acciones para corregirlo, repetirlo, anularlo o restaurarlo.
          </DialogDescription>
        </header>

        <dl class="receipt-lines">
          <div>
            <dt>Tipo</dt>
            <dd>{{ movementKinds[movement.kind] }}</dd>
          </div>
          <div v-if="movement.category_name">
            <dt>Categoría</dt>
            <dd>
              <button
                v-if="movement.category_id"
                type="button"
                class="receipt-link"
                :aria-label="`${movement.category_name}. Ver solo sus movimientos`"
                @click="emit('filter', { categoryId: movement.category_id, kind: movement.kind })"
              >
                <span class="receipt-dot" :style="{ background: color }" aria-hidden="true" />
                <span>{{ movement.category_name }}</span>
                <ChevronRight :size="16" aria-hidden="true" />
              </button>
              <template v-else>{{ movement.category_name }}</template>
            </dd>
          </div>
          <div v-for="line in lines" :key="line.label">
            <dt>{{ line.label }}</dt>
            <dd>
              <button
                type="button"
                class="receipt-link"
                :aria-label="`${line.entry.account_name}. Ver solo sus movimientos`"
                @click="emit('filter', { accountId: line.entry.account_id })"
              >
                <AccountMark :account="accounts?.get(line.entry.account_id)" />
                <span>{{ line.entry.account_name }}</span>
                <ChevronRight :size="16" aria-hidden="true" />
              </button>
            </dd>
          </div>
          <div>
            <dt>Fecha</dt>
            <dd>{{ formatDateTime(new Date(movement.occurred_at)) }}</dd>
          </div>
          <div v-if="note">
            <dt>Nota</dt>
            <dd>{{ note }}</dd>
          </div>
          <div v-if="cancelled">
            <dt>Estado</dt>
            <dd>Anulado</dd>
          </div>
        </dl>

        <div class="receipt-actions">
          <template v-if="editable && !cancelled">
            <button
              v-if="!adjustment"
              type="button"
              class="btn btn-outline"
              :disabled="busy"
              @click="emit('repeat')"
            >
              <Repeat2 :size="18" aria-hidden="true" /> Repetir
            </button>
            <button type="button" class="btn btn-primary" :disabled="busy" @click="emit('correct')">
              Corregir
            </button>
          </template>
          <button
            v-else-if="editable"
            type="button"
            class="btn btn-primary"
            :disabled="busy"
            @click="emit('restore')"
          >
            Restaurar
          </button>
        </div>
        <div class="receipt-more">
          <button
            v-if="editable && !cancelled"
            type="button"
            class="btn btn-ghost btn-small is-danger"
            :disabled="busy"
            @click="emit('cancel')"
          >
            Anular
          </button>
          <button
            type="button"
            class="btn btn-ghost btn-small"
            :aria-expanded="!!revisions"
            @click="showRevisions"
          >
            {{ revisions ? 'Ocultar cambios' : 'Cambios' }}
          </button>
        </div>

        <p v-if="loadingRevisions" class="muted" role="status">Cargando cambios…</p>
        <p v-if="revisionError" class="form-error" role="alert">{{ revisionError }}</p>
        <section v-if="revisions" class="revisions" aria-label="Historial de cambios">
          <p v-if="!revisions.length" class="muted">Sin correcciones ni anulaciones.</p>
          <ul v-else>
            <li v-for="revision in revisions" :key="revision.id">
              <strong>{{ revisionLabel(revision.action) }}</strong>
              <span class="muted">{{ formatDateTime(new Date(revision.created_at)) }}</span>
              <span class="muted">
                Antes: {{ formatDateTime(new Date(revision.snapshot.occurred_at)) }} ·
                {{ revisionAmounts(revision) }}
              </span>
              <span v-if="revision.snapshot.note" class="muted">{{ revision.snapshot.note }}</span>
            </li>
          </ul>
        </section>
      </DialogContent>
    </DialogPortal>
  </DialogRoot>
</template>
