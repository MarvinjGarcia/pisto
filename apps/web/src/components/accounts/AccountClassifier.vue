<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useApply } from '../../composables/useApply'
import { suggestAccountKind } from '../../lib/accountRules'
import { updateAccount, type Account, type AccountKind } from '../../lib/accounts'
import { accountKindStyles } from '../../lib/accountStyle'
import { formatAmount } from '../../lib/money'
import AccountDot from '../AccountDot.vue'
import ApplyFoot from '../ui/ApplyFoot.vue'
import SideSheet from '../ui/SideSheet.vue'

// Decir de qué tipo es cada cuenta que sigue como «Otra» (las importadas, por ejemplo). Propone según el
// nombre; nada se guarda hasta «Aplicar», y ni el saldo ni el nombre cambian. Las que se dejan como
// «Otra» al aplicar ya no se vuelven a ofrecer.
const props = defineProps<{
  open: boolean
  workspaceId: string
  /** Las que falta clasificar. */
  accounts: Account[]
  hidden: boolean
}>()
const emit = defineEmits<{
  'update:open': [value: boolean]
  saved: [account: Account]
  /** Todo aplicado; `left`, las que se quedan como «Otra» a propósito. */
  done: [applied: number, left: string[]]
}>()

const kinds = Object.keys(accountKindStyles) as AccountKind[]
interface Row {
  account: Account
  kind: AccountKind
  failed: boolean
}
const rows = ref<Row[]>([])
const { applying, progress, error, reset, apply } = useApply<Row>(
  async (row, signal) => {
    const { id, name, include_in_total } = row.account
    const saved = await updateAccount(
      props.workspaceId,
      id,
      { name, kind: row.kind, includeInTotal: include_in_total },
      signal,
    )
    rows.value = rows.value.filter((other) => other.account.id !== id)
    emit('saved', saved)
  },
  (count) =>
    `${count} ${count === 1 ? 'cuenta no se pudo actualizar' : 'cuentas no se pudieron actualizar'}`,
)

watch(
  () => props.open,
  (open) => {
    if (!open) return
    reset()
    rows.value = props.accounts.map((account) => ({
      account,
      kind: suggestAccountKind(account.name) ?? 'other',
      failed: false,
    }))
  },
  { immediate: true },
)
const chosen = computed(() => rows.value.filter((row) => row.kind !== 'other'))
const label = computed(() => {
  const count = chosen.value.length
  if (!count) return rows.value.length === 1 ? 'Dejarla como «Otra»' : 'Dejarlas como «Otra»'
  return `Aplicar ${count} ${count === 1 ? 'cambio' : 'cambios'}`
})

async function onApply() {
  const applied = await apply(chosen.value)
  if (applied === undefined) return
  emit(
    'done',
    applied,
    rows.value.map((row) => row.account.id),
  )
}
</script>

<template>
  <SideSheet
    :open="open"
    title="Clasificar cuentas"
    description="Elige de qué tipo es cada cuenta."
    @update:open="(value) => !applying && emit('update:open', value)"
  >
    <p>
      Estas cuentas figuran como «Otra». Te proponemos un tipo según su nombre: cambia el que no sea
      y aplica. Los saldos no cambian.
    </p>
    <ul class="review-list">
      <li v-for="row in rows" :key="row.account.id">
        <div class="review-head">
          <AccountDot :kind="row.kind" :icon="row.account.icon" :color="row.account.color" />
          <span class="movement-text">
            <span class="movement-title">{{ row.account.name }}</span>
            <span v-if="row.failed" class="field-error" role="alert"
              >No pudimos guardarlo. Inténtalo de nuevo.</span
            >
            <span v-else class="movement-sub tabular">{{
              hidden ? '••••' : formatAmount(row.account.balance_minor, row.account.currency)
            }}</span>
          </span>
        </div>
        <fieldset class="chip-choice" :disabled="applying">
          <legend class="visually-hidden">Tipo de {{ row.account.name }}</legend>
          <label
            v-for="kind in kinds"
            :key="kind"
            class="chip"
            :class="{ 'is-selected': row.kind === kind }"
          >
            <input
              v-model="row.kind"
              type="radio"
              class="visually-hidden"
              :name="`kind-${row.account.id}`"
              :value="kind"
              @change="row.failed = false"
            />
            {{ accountKindStyles[kind].short }}
          </label>
        </fieldset>
      </li>
    </ul>
    <ApplyFoot
      :label="label"
      :applying="applying"
      :progress="progress"
      :error="error"
      @apply="onApply"
      @cancel="emit('update:open', false)"
    />
  </SideSheet>
</template>
