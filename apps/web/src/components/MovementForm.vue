<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { Save, X } from '@lucide/vue'
import type { Account } from '../lib/accounts'
import type { Category } from '../lib/categories'
import {
  localDateTime,
  type Movement,
  type MovementChanges,
  type MovementKind,
} from '../lib/transactions'
import { parseAmountMinor } from '../lib/money'
const props = defineProps<{
  movement: Movement | null
  accounts: Account[]
  categories: Category[]
  busy: boolean
}>()
const emit = defineEmits<{ save: [data: MovementChanges]; cancel: [] }>()
const original = props.movement?.entries.find(
  (entry) => props.movement?.kind !== 'transfer' || BigInt(entry.amount_minor) < 0n,
)
const target = props.movement?.entries.find((entry) => BigInt(entry.amount_minor) > 0n)
const kind = ref<MovementKind>(
  props.movement?.kind === 'opening_balance' ? 'expense' : (props.movement?.kind ?? 'expense'),
)
const activeAccounts = computed(() => props.accounts.filter((value) => !value.archived_at))
const account = ref(original?.account_id ?? activeAccounts.value[0]?.id ?? '')
const category = ref(props.movement?.category_id ?? '')
const destination = ref(props.movement?.kind === 'transfer' ? (target?.account_id ?? '') : '')
const abs = original
  ? BigInt(original.amount_minor) < 0n
    ? -BigInt(original.amount_minor)
    : BigInt(original.amount_minor)
  : 0n
const amount = ref(original ? `${abs / 100n}.${String(abs % 100n).padStart(2, '0')}` : '')
const occurred = ref(localDateTime(props.movement?.occurred_at ?? new Date()))
const note = ref(props.movement?.note ?? '')
const error = ref('')
const selectedAccount = computed(() => props.accounts.find((value) => value.id === account.value))
const availableCategories = computed(() =>
  props.categories.filter((value) => value.kind === kind.value && !value.archived_at),
)
const destinations = computed(() =>
  activeAccounts.value.filter(
    (value) => value.id !== account.value && value.currency === selectedAccount.value?.currency,
  ),
)
watch(kind, () => {
  category.value = ''
  destination.value = ''
  error.value = ''
})
watch(destinations, (values) => {
  if (!values.some((value) => value.id === destination.value)) destination.value = ''
})
watch(
  () => props.accounts,
  (values) => {
    if (!account.value) account.value = values[0]?.id ?? ''
  },
)
function submit() {
  if (props.busy) return
  error.value = ''
  try {
    const minor = parseAmountMinor(amount.value)
    if (BigInt(minor) <= 0n) throw new Error('El importe debe ser mayor que cero.')
    if (!selectedAccount.value || selectedAccount.value.archived_at)
      throw new Error(
        'Selecciona una cuenta activa; restaura las cuentas archivadas antes de usarlas.',
      )
    if (
      kind.value === 'transfer' &&
      !destinations.value.some((value) => value.id === destination.value)
    )
      throw new Error('Selecciona otra cuenta de la misma moneda.')
    if (
      kind.value !== 'transfer' &&
      !availableCategories.value.some((value) => value.id === category.value)
    )
      throw new Error('Selecciona una categoría del tipo correcto.')
    const date = new Date(occurred.value)
    if (Number.isNaN(date.getTime()) || date.getFullYear() < 1900 || date.getFullYear() > 2100)
      throw new Error('Revisa la fecha del movimiento.')
    emit('save', {
      kind: kind.value,
      accountId: account.value,
      ...(kind.value === 'transfer'
        ? { destinationAccountId: destination.value }
        : { categoryId: category.value }),
      amountMinor: minor,
      occurredAt: date.toISOString(),
      note: note.value,
    })
  } catch (cause) {
    error.value = cause instanceof Error ? cause.message : 'Revisa los datos.'
  }
}
</script>
<template>
  <form class="account-form movement-form" @submit.prevent="submit">
    <h3>{{ movement ? 'Editar movimiento' : 'Nuevo movimiento' }}</h3>
    <p v-if="movement" class="form-hint">
      Si una cuenta o categoría del movimiento está archivada, restáurala antes de corregirlo o
      selecciona una activa.
    </p>
    <label
      >Tipo<select v-model="kind" name="movementKind" :disabled="busy || !!movement">
        <option value="expense">Gasto</option>
        <option value="income">Ingreso</option>
        <option value="transfer">Transferencia</option>
      </select></label
    >
    <label
      >{{ kind === 'transfer' ? 'Cuenta de origen' : 'Cuenta'
      }}<select v-model="account" name="movementAccount" required :disabled="busy">
        <option disabled value="">Selecciona una cuenta</option>
        <option v-for="value in activeAccounts" :key="value.id" :value="value.id">
          {{ value.name }} · {{ value.currency }}
        </option>
      </select></label
    >
    <label v-if="kind === 'transfer'"
      >Cuenta de destino<select
        v-model="destination"
        name="movementDestination"
        required
        :disabled="busy"
      >
        <option disabled value="">Selecciona otra cuenta</option>
        <option v-for="value in destinations" :key="value.id" :value="value.id">
          {{ value.name }} · {{ value.currency }}
        </option>
      </select></label
    >
    <label v-else
      >Categoría<select v-model="category" name="movementCategory" required :disabled="busy">
        <option disabled value="">Selecciona una categoría</option>
        <option v-for="value in availableCategories" :key="value.id" :value="value.id">
          {{ value.name }}
        </option>
      </select></label
    >
    <p v-if="kind !== 'transfer' && !availableCategories.length" class="form-hint">
      Crea primero una categoría de {{ kind === 'expense' ? 'gasto' : 'ingreso' }} en la sección
      Categorías.
    </p>
    <p v-if="kind === 'transfer' && !destinations.length" class="form-hint">
      Necesitas otra cuenta de la misma moneda para transferir.
    </p>
    <label
      >Importe · {{ selectedAccount?.currency ?? 'moneda de la cuenta'
      }}<input
        v-model="amount"
        name="movementAmount"
        type="text"
        inputmode="decimal"
        required
        :disabled="busy"
        placeholder="Ej. 125.50"
    /></label>
    <label
      >Fecha y hora local<input
        v-model="occurred"
        name="movementDate"
        type="datetime-local"
        step="1"
        required
        :disabled="busy"
    /></label>
    <label
      >Nota (opcional)<textarea
        v-model="note"
        name="movementNote"
        maxlength="1000"
        :disabled="busy"
        rows="3"
      />
    </label>
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>
    <div class="form-actions">
      <button type="submit" :disabled="busy">
        <Save :size="18" aria-hidden="true" />{{
          busy ? 'Guardando…' : 'Guardar movimiento'
        }}</button
      ><button type="button" class="secondary-button" :disabled="busy" @click="emit('cancel')">
        <X :size="18" aria-hidden="true" />Cancelar
      </button>
    </div>
  </form>
</template>
