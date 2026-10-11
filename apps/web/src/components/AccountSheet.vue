<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import type { Account, AccountChanges, AccountKind, Currency } from '../lib/accounts'
import { accountKindStyles } from '../lib/accountStyle'
import { currencySymbol, parseAmountMinor } from '../lib/money'
import SegmentedControl from './ui/SegmentedControl.vue'
import SideSheet from './ui/SideSheet.vue'

export type AccountDraft = AccountChanges & { currency: Currency; openingBalanceMinor: string }

const props = defineProps<{
  open: boolean
  /** La cuenta que se edita; `null` para crear una. */
  account: Account | null
  busy: boolean
  defaultCurrency: string
  /** Mensaje del servidor al guardar. */
  error?: string
}>()
const emit = defineEmits<{ 'update:open': [value: boolean]; save: [data: AccountDraft] }>()

const kinds = (Object.keys(accountKindStyles) as AccountKind[]).map((value) => ({
  value,
  label: accountKindStyles[value].short,
}))
const currencies = [
  { value: 'HNL', label: 'HNL · Lempira' },
  { value: 'USD', label: 'USD · Dólar' },
  { value: 'EUR', label: 'EUR · Euro' },
] as const

const name = ref('')
const kind = ref<AccountKind>('cash')
const currency = ref<Currency>('HNL')
const opening = ref('')
const included = ref(true)
const problems = ref<{ name?: string; opening?: string }>({})
const editing = computed(() => props.account !== null)

watch(
  () => props.open,
  (open) => {
    if (!open) return
    name.value = props.account?.name ?? ''
    kind.value = props.account?.kind ?? 'cash'
    currency.value = (
      ['HNL', 'USD', 'EUR'].includes(props.defaultCurrency) ? props.defaultCurrency : 'HNL'
    ) as Currency
    opening.value = ''
    included.value = props.account?.include_in_total ?? true
    problems.value = {}
  },
  { immediate: true },
)

function submit() {
  if (props.busy) return
  problems.value = {}
  if (!name.value.trim()) problems.value.name = 'Escribe un nombre para la cuenta.'
  let openingBalanceMinor = '0'
  if (!editing.value && opening.value.trim()) {
    try {
      openingBalanceMinor = parseAmountMinor(opening.value)
    } catch (cause) {
      problems.value.opening = cause instanceof Error ? cause.message : 'Revisa el saldo.'
    }
  }
  if (problems.value.name || problems.value.opening) return
  emit('save', {
    name: name.value.trim(),
    kind: kind.value,
    includeInTotal: included.value,
    currency: currency.value,
    openingBalanceMinor,
  })
}
</script>

<template>
  <SideSheet
    :open="open"
    :title="editing ? 'Editar cuenta' : 'Nueva cuenta'"
    description="Nombre, tipo, moneda y saldo inicial de la cuenta."
    @update:open="(value) => emit('update:open', value)"
  >
    <form class="movement-form" novalidate @submit.prevent="submit">
      <label class="field">
        <span>Nombre</span>
        <input
          id="account-name"
          v-model="name"
          maxlength="100"
          autocomplete="off"
          placeholder="Ej. Efectivo o Banco"
          :disabled="busy"
          :aria-invalid="problems.name ? 'true' : undefined"
          :aria-describedby="problems.name ? 'account-name-error' : undefined"
        />
        <small v-if="problems.name" id="account-name-error" class="field-error">{{
          problems.name
        }}</small>
      </label>

      <div class="field">
        <span class="group-label">Tipo</span>
        <SegmentedControl
          v-model="kind"
          :options="kinds"
          label="Tipo de cuenta"
          name="account-kind"
          :disabled="busy"
        />
      </div>

      <template v-if="!editing">
        <div class="field">
          <span class="group-label">Moneda</span>
          <SegmentedControl
            v-model="currency"
            :options="currencies"
            label="Moneda de la cuenta"
            name="account-currency"
            :disabled="busy"
          />
        </div>
        <label class="field">
          <span>Saldo inicial</span>
          <span class="input-prefix">
            <span class="prefix" aria-hidden="true">{{ currencySymbol(currency) }}</span>
            <input
              id="account-opening"
              v-model="opening"
              inputmode="decimal"
              autocomplete="off"
              placeholder="0.00"
              :disabled="busy"
              :aria-invalid="problems.opening ? 'true' : undefined"
              :aria-describedby="
                problems.opening ? 'account-opening-error' : 'account-opening-hint'
              "
            />
          </span>
          <small v-if="problems.opening" id="account-opening-error" class="field-error">{{
            problems.opening
          }}</small>
          <small v-else id="account-opening-hint" class="field-hint"
            >Lo que tienes ahora en esta cuenta. Si es una deuda, escribe un valor negativo (ej.
            -500.00).</small
          >
        </label>
      </template>
      <p v-else class="muted small">
        La moneda y el saldo inicial no se cambian aquí: los ajustes de saldo se registran como
        movimientos.
      </p>

      <label class="check-field">
        <input v-model="included" type="checkbox" :disabled="busy" />
        Incluir en el total de esta moneda
      </label>

      <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      <div class="sheet-actions">
        <button type="submit" class="btn btn-primary" :disabled="busy" :aria-busy="busy">
          {{ busy ? 'Guardando…' : editing ? 'Guardar cambios' : 'Crear cuenta' }}
        </button>
        <button
          type="button"
          class="btn btn-ghost"
          :disabled="busy"
          @click="emit('update:open', false)"
        >
          Cancelar
        </button>
      </div>
    </form>
  </SideSheet>
</template>
