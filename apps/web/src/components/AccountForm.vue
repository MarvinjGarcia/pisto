<script setup lang="ts">
import { ref, useId } from 'vue'
import { Save, X } from '@lucide/vue'
import {
  accountKinds,
  type Account,
  type AccountChanges,
  type AccountKind,
  type Currency,
} from '../lib/accounts'
import { parseAmountMinor } from '../lib/money'

const props = defineProps<{ account: Account | null; busy: boolean; defaultCurrency: string }>()
const emit = defineEmits<{
  save: [data: AccountChanges & { currency: Currency; openingBalanceMinor: string }]
  cancel: []
}>()
const name = ref(props.account?.name ?? '')
const kind = ref<AccountKind>(props.account?.kind ?? 'cash')
const currency = ref<Currency>(
  (['HNL', 'USD', 'EUR'].includes(props.defaultCurrency)
    ? props.defaultCurrency
    : 'HNL') as Currency,
)
const opening = ref('0.00')
const include = ref(props.account?.include_in_total ?? true)
const error = ref('')
const helpId = useId()

function submit() {
  if (props.busy) return
  error.value = ''
  if (!name.value.trim()) {
    error.value = 'Escribe un nombre para la cuenta.'
    return
  }
  try {
    emit('save', {
      name: name.value.trim(),
      kind: kind.value,
      includeInTotal: include.value,
      currency: currency.value,
      openingBalanceMinor: props.account ? '0' : parseAmountMinor(opening.value),
    })
  } catch (cause) {
    error.value = cause instanceof Error ? cause.message : 'Revisa el saldo.'
  }
}
</script>

<template>
  <form class="account-form" @submit.prevent="submit">
    <h3>{{ account ? 'Editar cuenta' : 'Nueva cuenta' }}</h3>
    <label
      >Nombre<input
        v-model="name"
        name="accountName"
        required
        maxlength="100"
        :disabled="busy"
        autocomplete="off"
        placeholder="Ej. Efectivo o Banco"
    /></label>
    <label
      >Tipo<select v-model="kind" name="kind" :disabled="busy">
        <option v-for="(label, value) in accountKinds" :key="value" :value="value">
          {{ label }}
        </option>
      </select></label
    >
    <template v-if="!account">
      <label
        >Moneda<select v-model="currency" name="currency" :disabled="busy">
          <option value="HNL">HNL · Lempira</option>
          <option value="USD">USD · Dólar</option>
          <option value="EUR">EUR · Euro</option>
        </select></label
      >
      <label
        >Saldo inicial<input
          v-model="opening"
          name="openingBalance"
          type="text"
          inputmode="decimal"
          required
          :disabled="busy"
          :aria-describedby="helpId"
      /></label>
      <small :id="helpId"
        >Máximo dos decimales, sin separadores de miles. Para una deuda, escribe un valor negativo
        (ej. -500.00).</small
      >
    </template>
    <p v-else class="form-hint">
      La moneda y el saldo inicial no se modifican aquí: los cambios de saldo se registrarán como
      movimientos.
    </p>
    <label class="checkbox-label"
      ><input v-model="include" type="checkbox" :disabled="busy" /> Incluir en el total de esta
      moneda</label
    >
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>
    <div class="form-actions">
      <button type="submit" :disabled="busy">
        <Save :size="18" aria-hidden="true" /> {{ busy ? 'Guardando…' : 'Guardar cuenta' }}
      </button>
      <button type="button" class="secondary-button" :disabled="busy" @click="emit('cancel')">
        <X :size="18" aria-hidden="true" /> Cancelar
      </button>
    </div>
  </form>
</template>
