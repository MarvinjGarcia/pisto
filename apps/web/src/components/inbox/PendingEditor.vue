<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { Trash2 } from '@lucide/vue'
import type { Account } from '../../lib/accounts'
import type { Category } from '../../lib/categories'
import { sourceOf, type PendingMovement } from '../../lib/inbox'
import { occurredAtFor, toDateInput, whenOf } from '../../lib/movementForm'
import { missingOf, similarTo, type PendingDraft } from '../../lib/pendingDraft'
import AccountCards from '../movements/AccountCards.vue'
import AmountField from '../movements/AmountField.vue'
import CategoryTiles from '../movements/CategoryTiles.vue'
import DatePill from '../movements/DatePill.vue'
import NotePill from '../movements/NotePill.vue'
import SegmentedControl from '../ui/SegmentedControl.vue'

// Revisar un aviso: tipo, importe, fecha, nota, cuenta y categoría. Cada cambio se ve en la lista al
// momento y se conserva aunque se pase a otro; nada se guarda hasta confirmarlo.
const props = defineProps<{
  item: PendingMovement
  draft: PendingDraft
  /** Solo las de su moneda. */
  accounts: Account[]
  /** Las de su tipo, las más usadas primero. */
  categories: Category[]
  related: boolean
  hidden: boolean
  busy: boolean
  error: string
}>()
const emit = defineEmits<{
  change: [patch: Partial<PendingDraft>]
  confirm: []
  discard: []
}>()

const field = <K extends keyof PendingDraft>(key: K) =>
  computed<PendingDraft[K]>({
    get: () => props.draft[key],
    set: (value) => emit('change', { [key]: value }),
  })
const kind = field('kind')
const amount = field('amount')
const note = field('note')
const account = field('accountId')
const destination = field('destinationId')
const category = field('categoryId')

const when = ref(whenOf(props.draft.occurred))
const picked = ref(toDateInput(props.draft.occurred))
watch([when, picked], () => {
  if (when.value === 'other' && !picked.value) return
  // El día que se elija, con la hora que dijo el banco.
  const occurred = occurredAtFor(when.value, picked.value, new Date(props.item.occurred_at))
  emit('change', { occurred })
})

const missing = computed(() =>
  when.value === 'other' && !picked.value ? 'Elige la fecha' : missingOf(props.draft),
)
const warning = computed(() =>
  props.item.duplicate
    ? `¿Ya lo anotaste? Se parece a ${similarTo(props.item.duplicate)}. Si es el mismo, descártalo.`
    : props.related
      ? 'Otro aviso tiene el mismo importe. Si es el mismo pago, confirma uno y descarta el otro.'
      : '',
)
const destinations = computed(() => props.accounts.filter((a) => a.id !== props.draft.accountId))
const kinds = [
  { value: 'expense', label: 'Gasto' },
  { value: 'income', label: 'Ingreso' },
  { value: 'transfer', label: 'Transferir' },
] as const
</script>

<template>
  <form class="entry-form pending-editor" novalidate @submit.prevent="!missing && emit('confirm')">
    <div class="entry-body">
      <p v-if="warning" class="attention">{{ warning }}</p>
      <SegmentedControl
        v-model="kind"
        :options="kinds"
        label="Tipo de movimiento"
        name="pending-kind"
        :disabled="busy"
      />
      <div class="entry-amount">
        <AmountField
          id="pending-amount"
          v-model="amount"
          :currency="item.currency"
          :income="kind === 'income'"
          :disabled="busy"
        />
      </div>
      <div class="entry-pills">
        <DatePill v-model:when="when" v-model:picked="picked" :disabled="busy" />
        <NotePill id="pending-note" v-model="note" :disabled="busy" />
      </div>

      <div class="entry-block">
        <h3 class="group-label">
          {{ kind === 'income' ? '¿A qué cuenta entró?' : '¿De qué cuenta salió?' }}
        </h3>
        <p v-if="!accounts.length" class="muted">
          No tienes cuentas en {{ item.currency }}.
          <RouterLink to="/dashboard/accounts?create=1">Crea una en Cuentas</RouterLink>.
        </p>
        <AccountCards
          v-else
          v-model="account"
          :accounts="accounts"
          :label="kind === 'income' ? '¿A qué cuenta entró?' : '¿De qué cuenta salió?'"
          name="pending-account"
          :hidden="hidden"
          :disabled="busy"
        />
        <p v-if="item.instrument && accounts.length" class="muted small">
          Pisto recordará esta cuenta para {{ sourceOf(item) }}.
        </p>
      </div>
      <Transition name="entry-swap" mode="out-in">
        <div v-if="kind === 'transfer'" key="transfer" class="entry-block">
          <h3 class="group-label">¿A qué cuenta fue?</h3>
          <p v-if="!destinations.length" class="muted">
            Necesitas otra cuenta en {{ item.currency }} para una transferencia.
          </p>
          <AccountCards
            v-else
            v-model="destination"
            :accounts="destinations"
            label="¿A qué cuenta fue?"
            name="pending-destination"
            :hidden="hidden"
            :disabled="busy"
          />
        </div>
        <div v-else :key="kind" class="entry-block">
          <h3 class="group-label">Categoría</h3>
          <p v-if="!categories.length" class="muted">
            Aún no tienes categorías de este tipo.
            <RouterLink to="/dashboard/categories">Crea una en Categorías</RouterLink>.
          </p>
          <CategoryTiles
            v-else
            v-model="category"
            :categories="categories"
            :suggested="draft.guessed"
            :disabled="busy"
            without-new
          />
        </div>
      </Transition>
    </div>

    <footer class="entry-foot">
      <p v-if="error" class="form-error small" role="alert">{{ error }}</p>
      <div class="entry-actions">
        <button
          type="button"
          class="btn btn-outline is-danger"
          :disabled="busy"
          @click="emit('discard')"
        >
          <Trash2 :size="18" aria-hidden="true" />
          Descartar
        </button>
        <button
          type="submit"
          class="btn btn-primary"
          :disabled="busy || !!missing"
          :aria-busy="busy"
        >
          <span v-if="busy" class="spinner" aria-hidden="true" />
          {{ busy ? 'Guardando…' : missing || 'Confirmar' }}
        </button>
      </div>
    </footer>
  </form>
</template>
