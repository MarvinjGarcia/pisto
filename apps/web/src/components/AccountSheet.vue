<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { Check, Search } from '@lucide/vue'
import type { Account, AccountChanges, AccountKind, Currency } from '../lib/accounts'
import { accountKindStyles } from '../lib/accountStyle'
import { categoryIcon, categoryIconCatalog, categoryIconGroups } from '../lib/categoryIcons'
import { categoryPalette, isHexColor, paletteName } from '../lib/categoryPalette'
import { foldText } from '../lib/search'
import { currencySymbol, parseAmountMinor, typedFromMinor } from '../lib/money'
import AccountDot from './AccountDot.vue'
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
const balance = ref('')
const included = ref(true)
const color = ref(accountKindStyles.cash.color)
const icon = ref('banknote')
const search = ref('')
const appearanceCustomized = ref(false)
const problems = ref<{ name?: string; opening?: string }>({})
const editing = computed(() => props.account !== null)

watch(
  () => props.open,
  (open) => {
    if (!open) return
    name.value = props.account?.name ?? ''
    kind.value = props.account?.kind ?? 'cash'
    const defaults = accountKindStyles[kind.value]
    color.value = isHexColor(props.account?.color)
      ? props.account!.color!.toLowerCase()
      : defaults.color
    icon.value = props.account?.icon
      ? categoryIcon(props.account.icon).id
      : categoryIconName(kind.value)
    search.value = ''
    appearanceCustomized.value = Boolean(props.account?.color || props.account?.icon)
    currency.value = (
      ['HNL', 'USD', 'EUR'].includes(props.defaultCurrency) ? props.defaultCurrency : 'HNL'
    ) as Currency
    opening.value = ''
    balance.value = props.account ? `${BigInt(props.account.balance_minor) < 0n ? '-' : ''}${typedFromMinor(BigInt(props.account.balance_minor))}` : ''
    included.value = props.account?.include_in_total ?? true
    problems.value = {}
  },
  { immediate: true },
)

function categoryIconName(value: AccountKind) {
  return value === 'cash'
    ? 'banknote'
    : value === 'bank'
      ? 'landmark'
      : value === 'cooperative'
        ? 'users'
        : value === 'credit'
          ? 'credit-card'
          : 'wallet'
}

watch(kind, (value) => {
  if (appearanceCustomized.value) return
  color.value = accountKindStyles[value].color
  icon.value = categoryIconName(value)
})

const colors = computed(() =>
  categoryPalette.some((item) => item.hex === color.value)
    ? categoryPalette
    : [{ hex: color.value, name: 'Actual' }, ...categoryPalette],
)
const matches = computed(() => {
  const query = foldText(search.value.trim())
  return categoryIconCatalog.filter(
    (item) => !query || foldText(`${item.label} ${item.group} ${item.keywords}`).includes(query),
  )
})
const sections = computed(() =>
  search.value.trim()
    ? [{ title: '', icons: matches.value }]
    : categoryIconGroups.map((group) => ({
        title: group,
        icons: categoryIconCatalog.filter((item) => item.group === group),
      })),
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
  let balanceMinor: string | undefined
  if (editing.value) {
    try {
      balanceMinor = parseAmountMinor(balance.value)
    } catch (cause) {
      problems.value.opening = cause instanceof Error ? cause.message : 'Revisa el saldo.'
    }
  }
  if (problems.value.name || problems.value.opening) return
  emit('save', {
    name: name.value.trim(),
    kind: kind.value,
    color: color.value,
    icon: icon.value,
    includeInTotal: included.value,
    currency: currency.value,
    openingBalanceMinor,
    ...(balanceMinor !== undefined ? { balanceMinor } : {}),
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
      <div class="category-preview">
        <AccountDot :kind="kind" :icon="icon" :color="color" :size="48" />
        <strong>{{ name.trim() || 'Vista previa' }}</strong>
      </div>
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

      <fieldset class="swatches" :disabled="busy">
        <legend class="group-label">Color · {{ paletteName(color) }}</legend>
        <div class="swatch-grid">
          <label
            v-for="option in colors"
            :key="option.hex"
            class="color-swatch"
            :class="{ 'is-selected': color === option.hex }"
            :style="{ '--swatch': option.hex }"
          >
            <input
              v-model="color"
              type="radio"
              class="visually-hidden"
              name="account-color"
              :value="option.hex"
              :aria-label="option.name"
              @change="appearanceCustomized = true"
            />
            <Check v-if="color === option.hex" :size="18" aria-hidden="true" />
          </label>
        </div>
      </fieldset>

      <div class="field">
        <span class="group-label">Icono · {{ categoryIcon(icon).label }}</span>
        <div class="search-field">
          <Search :size="18" aria-hidden="true" />
          <label class="visually-hidden" for="account-icon-search">Buscar un icono</label>
          <input
            id="account-icon-search"
            v-model="search"
            type="search"
            placeholder="Buscar: banco, tarjeta, ahorro…"
            autocomplete="off"
            :disabled="busy"
            @keydown.enter.prevent
          />
        </div>
        <fieldset class="icon-picker" :disabled="busy">
          <legend class="visually-hidden">Icono de la cuenta</legend>
          <p v-if="!matches.length" class="muted small" role="status">
            No hay iconos para «{{ search.trim() }}».
          </p>
          <template v-for="section in sections" :key="section.title">
            <h3 v-if="section.title && section.icons.length" class="icon-group">
              {{ section.title }}
            </h3>
            <div class="icon-grid">
              <label
                v-for="item in section.icons"
                :key="item.id"
                class="icon-option"
                :class="{ 'is-selected': icon === item.id }"
                :style="{ '--dot': color }"
                :title="item.label"
              >
                <input
                  v-model="icon"
                  type="radio"
                  class="visually-hidden"
                  name="account-icon"
                  :value="item.id"
                  :aria-label="item.label"
                  @change="appearanceCustomized = true"
                />
                <component :is="item.component" :size="22" aria-hidden="true" />
              </label>
            </div>
          </template>
        </fieldset>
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
      <label v-else class="field">
        <span>Saldo actual · {{ account?.currency }}</span>
        <span class="input-prefix">
          <span class="prefix" aria-hidden="true">{{ currencySymbol(account?.currency ?? currency) }}</span>
          <input id="account-balance" v-model="balance" inputmode="decimal" autocomplete="off"
            :disabled="busy" :aria-invalid="problems.opening ? 'true' : undefined" />
        </span>
        <small v-if="problems.opening" class="field-error">{{ problems.opening }}</small>
        <small v-else class="field-hint">La diferencia se registrará como ingreso o gasto por ajuste de saldo.</small>
      </label>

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
