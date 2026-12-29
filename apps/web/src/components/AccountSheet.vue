<script setup lang="ts">
import { computed, nextTick, ref, watch } from 'vue'
import { Check, Palette } from '@lucide/vue'
import type { Account, AccountChanges, AccountKind, Currency } from '../lib/accounts'
import { suggestAccountKind } from '../lib/accountRules'
import {
  accountCardPaint,
  accountDisplayColor,
  accountKindStyle,
  accountKindStyles,
  cardDesigns,
  cardPalette,
} from '../lib/accountStyle'
import { categoryIcon } from '../lib/categoryIcons'
import { currencyCodes, formatAmount, parseAmountMinor, typedFromMinor } from '../lib/money'
import { useConfirm } from '../stores/confirm'
import AmountField from './movements/AmountField.vue'
import ColorSwatches from './ui/ColorSwatches.vue'
import IconPicker from './ui/IconPicker.vue'
import SegmentedControl from './ui/SegmentedControl.vue'
import SideSheet from './ui/SideSheet.vue'
import AccountCard from './wallet/AccountCard.vue'
import CardPattern from './wallet/CardPattern.vue'

// Crear o editar una cuenta. La tarjeta de arriba se va pintando con lo que se escribe; su botón
// «Diseño» lleva al color, el fondo y el icono. El saldo se escribe siempre en positivo: si es lo que se
// debe, lo dice la pregunta («¿Cuánto debes hoy?») y no un signo.
export type AccountDraft = AccountChanges & { currency: Currency; openingBalanceMinor: string }

const props = defineProps<{
  open: boolean
  /** La cuenta que se edita, como la tiene el servidor; `null` para crear una. */
  account: Account | null
  busy: boolean
  /** No se sabe si llegó a guardarse: solo se puede reintentar con los mismos datos. */
  unsure?: boolean
  defaultCurrency: string
  /** Mensaje del servidor al guardar. */
  error?: string
  /** Saldos ocultos: el campo del saldo sale vacío, y vacío no lo cambia. */
  hideBalance?: boolean
}>()
const emit = defineEmits<{
  'update:open': [value: boolean]
  /** `kindChosen`: el tipo lo eligió la persona, no lo propuso el nombre. */
  save: [data: AccountDraft, kindChosen: boolean]
}>()
const confirm = useConfirm()

const kinds = Object.keys(accountKindStyles) as AccountKind[]
const currencies = currencyCodes.map((value) => ({ value, label: value }))

const name = ref('')
const kind = ref<AccountKind>('cash')
const currency = ref<Currency>('HNL')
/** Sin signo ni comas. */
const typed = ref('')
const negative = ref(false)
const included = ref(true)
const color = ref('')
const icon = ref('')
const design = ref('plain')
/** Lo que la persona ya decidió no lo cambia una propuesta. */
const kindChosen = ref(false)
const signChosen = ref(false)
const styleChosen = ref(false)
const looks = ref(false)
const problems = ref<{ name?: string; balance?: string }>({})
const untouched = ref('')

const creating = computed(() => props.account === null)
const locked = computed(() => props.busy || !!props.unsure)
const balanceNow = computed(() => BigInt(props.account?.balance_minor ?? '0'))

/** Lo escrito en centavos y sin signo; nada si está vacío. */
const typedMinor = computed(() => {
  const text = typed.value.replace(/\.$/, '')
  if (!text) return null
  try {
    return BigInt(parseAmountMinor(text))
  } catch {
    return null
  }
})
/** El saldo con el que quedará: vacío es cero al crear y, al editar, el que tiene. */
const target = computed(() =>
  typedMinor.value === null
    ? balanceNow.value
    : negative.value
      ? -typedMinor.value
      : typedMinor.value,
)
const state = computed(() =>
  JSON.stringify([
    name.value.trim(),
    kind.value,
    currency.value,
    target.value.toString(),
    included.value,
    icon.value,
    color.value,
    design.value,
  ]),
)
const dirty = computed(() => state.value !== untouched.value)

watch(
  () => props.open,
  (open) => {
    if (!open) return
    const account = props.account
    name.value = account?.name ?? ''
    kind.value = account?.kind ?? 'cash'
    color.value = accountDisplayColor(kind.value, account?.color).toLowerCase()
    icon.value = account?.icon
      ? categoryIcon(account.icon).id
      : accountKindStyle(account?.kind ?? 'cash').iconId
    design.value = account?.card_design ?? 'plain'
    currency.value = (account?.currency ??
      currencyCodes.find((code) => code === props.defaultCurrency) ??
      'HNL') as Currency
    included.value = account?.include_in_total ?? true
    const known = !!account && !props.hideBalance
    typed.value = known ? typedFromMinor(balanceNow.value) : ''
    // Oculto, el signo también delataría una deuda: se propone el de su tipo.
    negative.value =
      known && balanceNow.value !== 0n ? balanceNow.value < 0n : kind.value === 'credit'
    kindChosen.value = signChosen.value = looks.value = false
    styleChosen.value = Boolean(account?.color || account?.icon)
    problems.value = {}
    untouched.value = state.value
  },
  { immediate: true },
)

// ------------------------------------------------------------------ lo que elige
function applyKind(value: AccountKind) {
  kind.value = value
  if (!styleChosen.value) {
    color.value = accountKindStyles[value].color
    icon.value = accountKindStyles[value].iconId
  }
  // En una tarjeta de crédito se empieza por lo que se debe. Una cuenta con saldo ya tiene su signo.
  if (!signChosen.value && (creating.value || props.hideBalance || balanceNow.value === 0n))
    negative.value = value === 'credit'
}
function onName() {
  delete problems.value.name
  if (!creating.value || kindChosen.value) return
  const guess = suggestAccountKind(name.value)
  if (guess && guess !== kind.value) applyKind(guess)
}
function chooseKind(value: AccountKind) {
  kindChosen.value = true
  applyKind(value)
}
function flip(to = !negative.value) {
  negative.value = to
  signChosen.value = true
}
/** El campo no lleva signo: quien teclea «-» dice que es lo que debe. */
function onSign(event: KeyboardEvent) {
  if (event.key !== '-') return
  event.preventDefault()
  flip(true)
}

const credit = computed(() => kind.value === 'credit')
const question = computed(() =>
  credit.value
    ? negative.value
      ? '¿Cuánto debes hoy?'
      : '¿Cuánto tienes a favor?'
    : negative.value
      ? '¿De cuánto es el saldo negativo?'
      : '¿Cuánto hay hoy?',
)
const flipLabel = computed(() =>
  credit.value
    ? negative.value
      ? 'Tengo saldo a favor'
      : 'Debo dinero'
    : negative.value
      ? 'Está en positivo'
      : 'Está en negativo',
)
/** De cuánto será el ajuste, antes de guardar: se anota como un ingreso o un gasto. */
const adjustment = computed(() => {
  if (creating.value) return ''
  if (props.hideBalance)
    return typedMinor.value === null
      ? 'Déjalo vacío para no cambiarlo.'
      : 'Al guardar, la diferencia se anota como un ajuste.'
  const delta = target.value - balanceNow.value
  return delta === 0n
    ? 'Si lo cambias, la diferencia se anota como un ajuste.'
    : `Al guardar se anota un ajuste de ${formatAmount(delta, currency.value, { signed: true })}, como ${delta < 0n ? 'gasto' : 'ingreso'}.`
})

// ------------------------------------------------------------------ la tarjeta
const preview = computed<Account>(() => ({
  id: props.account?.id ?? 'new',
  workspace_id: '',
  name: name.value.trim() || 'Nueva cuenta',
  kind: kind.value,
  currency: currency.value,
  color: color.value,
  icon: icon.value,
  card_design: design.value,
  include_in_total: included.value,
  balance_minor: target.value.toString(),
}))
const paint = computed(() => accountCardPaint(preview.value))
const swatchPaint = (id: string) => {
  const { base, end, ink } = accountCardPaint({ ...preview.value, card_design: id })
  return { '--card': base, '--card-end': end, '--card-ink': ink }
}

// ------------------------------------------------------------------ cerrar y guardar
function onAutoFocus(event: Event) {
  if (!creating.value) return
  event.preventDefault()
  document.getElementById('account-name')?.focus()
}
async function close() {
  if (props.busy) return
  if (
    (props.unsure || dirty.value) &&
    !(await confirm({
      title: props.unsure ? '¿Salir sin confirmar?' : '¿Salir sin guardar?',
      message: props.unsure
        ? creating.value
          ? 'No sabemos si la cuenta llegó a guardarse. Búscala en la lista antes de crearla otra vez.'
          : 'No sabemos si los cambios llegaron a guardarse. Revisa la cuenta al salir.'
        : creating.value
          ? 'La cuenta aún no se ha guardado.'
          : `Los cambios de «${props.account!.name}» no se han guardado.`,
      confirmLabel: props.unsure ? 'Salir' : 'Descartar',
      cancelLabel: 'Seguir aquí',
      tone: 'danger',
    }))
  )
    return
  emit('update:open', false)
}
async function submit() {
  if (props.busy) return
  problems.value = {}
  if (!name.value.trim()) problems.value.name = 'Escribe un nombre para la cuenta.'
  if (typed.value && typedMinor.value === null) problems.value.balance = 'Ese saldo es muy grande.'
  else if (!creating.value && !props.hideBalance && typedMinor.value === null)
    problems.value.balance = 'Escribe cuánto hay. Si no hay nada, pon 0.'
  if (problems.value.name || problems.value.balance) {
    looks.value = false
    await nextTick()
    document.getElementById(problems.value.name ? 'account-name' : 'account-balance')?.focus()
    return
  }
  emit(
    'save',
    {
      name: name.value.trim(),
      kind: kind.value,
      color: color.value,
      icon: icon.value,
      cardDesign: design.value,
      includeInTotal: included.value,
      currency: currency.value,
      openingBalanceMinor: creating.value ? target.value.toString() : '0',
      ...(!creating.value && typedMinor.value !== null
        ? { balanceMinor: target.value.toString() }
        : {}),
    },
    kindChosen.value,
  )
}
</script>

<template>
  <SideSheet
    :open="open"
    :title="creating ? 'Nueva cuenta' : 'Editar cuenta'"
    description="Nombre, tipo, saldo y diseño de la cuenta."
    @update:open="(value) => !value && close()"
    @auto-focus="onAutoFocus"
  >
    <form class="movement-form account-form" novalidate @submit.prevent="submit">
      <div class="account-preview">
        <AccountCard :account="preview" :hidden="!!hideBalance && !creating" fixed>
          <button
            type="button"
            class="card-action"
            :style="{ background: paint.ink, color: paint.base }"
            :aria-pressed="looks"
            :disabled="busy"
            @click="looks = !looks"
          >
            <component :is="looks ? Check : Palette" :size="15" aria-hidden="true" />
            {{ looks ? 'Listo' : 'Diseño' }}
          </button>
        </AccountCard>
      </div>

      <Transition name="entry-swap" mode="out-in">
        <div v-if="!looks" key="data" class="form-part">
          <label class="field">
            <span>Nombre</span>
            <input
              id="account-name"
              v-model="name"
              maxlength="100"
              autocomplete="off"
              placeholder="Ej. Efectivo o Banco"
              :disabled="locked"
              :aria-invalid="problems.name ? 'true' : undefined"
              :aria-describedby="problems.name ? 'account-name-error' : undefined"
              @input="onName"
            />
            <small v-if="problems.name" id="account-name-error" class="field-error">{{
              problems.name
            }}</small>
          </label>

          <fieldset class="chip-choice" :disabled="locked">
            <legend class="visually-hidden">Tipo de cuenta</legend>
            <label
              v-for="value in kinds"
              :key="value"
              class="chip"
              :class="{ 'is-selected': kind === value }"
            >
              <input
                type="radio"
                class="visually-hidden"
                name="account-kind"
                :value="value"
                :checked="kind === value"
                @change="chooseKind(value)"
              />
              <component :is="accountKindStyles[value].icon" :size="17" aria-hidden="true" />
              {{ accountKindStyles[value].short }}
            </label>
          </fieldset>

          <div class="balance-field">
            <div class="card-line">
              <span class="group-label">{{ question }}</span>
              <SegmentedControl
                v-if="creating"
                v-model="currency"
                class="is-small"
                :options="currencies"
                label="Moneda de la cuenta"
                name="account-currency"
                :disabled="locked"
              />
            </div>
            <AmountField
              id="account-balance"
              v-model="typed"
              :currency="currency"
              :label="`${question} En ${currency}`"
              :placeholder="hideBalance && !creating ? '••••' : '0.00'"
              :units="13"
              :invalid="!!problems.balance"
              :disabled="locked"
              @input="delete problems.balance"
              @keydown="onSign"
            />
            <small v-if="problems.balance" class="field-error" role="alert">{{
              problems.balance
            }}</small>
            <button type="button" class="link-button" :disabled="locked" @click="flip()">
              {{ flipLabel }}
            </button>
            <small v-if="adjustment" class="field-hint" role="status">{{ adjustment }}</small>
          </div>

          <label class="switch-field">
            Suma a tu total
            <input v-model="included" type="checkbox" role="switch" :disabled="locked" />
          </label>
        </div>

        <div v-else key="looks" class="form-part">
          <ColorSwatches
            v-model="color"
            :palette="cardPalette"
            name="account-color"
            customizable
            :disabled="locked"
            @pick="styleChosen = true"
          />
          <fieldset class="swatches" :disabled="locked">
            <legend class="group-label">
              Fondo de la tarjeta ·
              {{ cardDesigns[design as keyof typeof cardDesigns] ?? 'Liso' }}
            </legend>
            <div class="design-grid">
              <label
                v-for="(label, id) in cardDesigns"
                :key="id"
                class="design-option"
                :class="{ 'is-selected': design === id }"
              >
                <input
                  v-model="design"
                  type="radio"
                  class="visually-hidden"
                  name="account-design"
                  :value="id"
                />
                <span class="design-swatch" :style="swatchPaint(id)"
                  ><CardPattern :design="id"
                /></span>
                {{ label }}
              </label>
            </div>
          </fieldset>
          <div class="field">
            <span class="group-label">Icono · {{ categoryIcon(icon).label }}</span>
            <IconPicker
              v-model="icon"
              name="account-icon"
              label="Icono de la cuenta"
              :color="color"
              placeholder="Buscar: banco, tarjeta, ahorro…"
              :disabled="locked"
              @pick="styleChosen = true"
            />
          </div>
        </div>
      </Transition>

      <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      <div class="sheet-actions">
        <button type="submit" class="btn btn-primary" :disabled="busy" :aria-busy="busy">
          {{
            busy
              ? 'Guardando…'
              : unsure
                ? 'Reintentar guardado'
                : creating
                  ? 'Crear cuenta'
                  : 'Guardar cambios'
          }}
        </button>
        <button type="button" class="btn btn-ghost" :disabled="busy" @click="close">
          Cancelar
        </button>
      </div>
    </form>
  </SideSheet>
</template>
