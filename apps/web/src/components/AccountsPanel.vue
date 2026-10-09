<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import {
  Banknote,
  Landmark,
  CreditCard,
  Wallet,
  Plus,
  Pencil,
  Archive,
  ArchiveRestore,
} from '@lucide/vue'
import {
  accountKinds,
  createAccount,
  listAccounts,
  updateAccount,
  setAccountArchived,
  type Account,
  type AccountChanges,
  type Currency,
} from '../lib/accounts'
import type { Identity } from '../lib/api'
import { formatMoney } from '../lib/money'
import AccountForm from './AccountForm.vue'

const props = defineProps<{ workspace: Identity['workspaces'][number]; refreshKey?: number }>()
const emit = defineEmits<{ changed: [] }>()
const accounts = ref<Account[]>([])
const loading = ref(true)
const loaded = ref(false)
const saving = ref(false)
const error = ref('')
const message = ref('')
const formOpen = ref(false)
const editing = ref<Account | null>(null)
const operationId = ref('')
const abort = new AbortController()
const canWrite = computed(() => ['owner', 'admin', 'member'].includes(props.workspace.role))
const icons = { cash: Banknote, bank: Landmark, credit: CreditCard, other: Wallet }
const status = ref<'active' | 'archived' | 'all'>('active')
const visible = computed(() =>
  accounts.value.filter(
    (a) =>
      status.value === 'all' || (status.value === 'archived' ? !!a.archived_at : !a.archived_at),
  ),
)
const totals = computed(() => {
  const values: Record<string, bigint> = {}
  for (const account of accounts.value)
    if (account.include_in_total) {
      values[account.currency] = (values[account.currency] ?? 0n) + BigInt(account.balance_minor)
    }
  return Object.entries(values).map(([currency, value]) => ({
    currency,
    formatted: formatMoney(value.toString(), currency),
  }))
})

async function load() {
  loading.value = true
  error.value = ''
  try {
    accounts.value = await listAccounts(props.workspace.id, abort.signal, 'all')
    loaded.value = true
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value = cause instanceof Error ? cause.message : 'No pudimos cargar las cuentas.'
  } finally {
    loading.value = false
  }
}

function open(account: Account | null) {
  if (saving.value || account?.archived_at) return
  editing.value = account
  operationId.value = crypto.randomUUID()
  error.value = ''
  message.value = ''
  formOpen.value = true
}

function cancel() {
  formOpen.value = false
  error.value = ''
}

async function save(data: AccountChanges & { currency: Currency; openingBalanceMinor: string }) {
  if (saving.value) return
  saving.value = true
  error.value = ''
  try {
    const changes = { name: data.name, kind: data.kind, includeInTotal: data.includeInTotal }
    const saved = editing.value
      ? await updateAccount(props.workspace.id, editing.value.id, changes, abort.signal)
      : await createAccount(
          props.workspace.id,
          { ...data, operationId: operationId.value },
          abort.signal,
        )
    const index = accounts.value.findIndex((account) => account.id === saved.id)
    if (index < 0) accounts.value.push(saved)
    else accounts.value[index] = saved
    message.value = editing.value ? 'Cuenta actualizada.' : 'Cuenta creada.'
    formOpen.value = false
    emit('changed')
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value =
        cause instanceof Error
          ? cause.message
          : 'No pudimos guardar. Reintenta sin cambiar los datos.'
  } finally {
    saving.value = false
  }
}
async function changeArchive(account: Account) {
  if (saving.value || formOpen.value) return
  const archived = !account.archived_at
  if (
    archived &&
    !window.confirm(
      `¿Archivar ${account.name}? Su saldo e historial se conservan y no podrá usarse en movimientos nuevos.`,
    )
  )
    return
  saving.value = true
  error.value = ''
  try {
    const saved = await setAccountArchived(props.workspace.id, account.id, archived, abort.signal)
    accounts.value = accounts.value.map((a) => (a.id === saved.id ? saved : a))
    message.value = archived
      ? 'Cuenta archivada. El saldo y el historial se conservan.'
      : 'Cuenta restaurada.'
    emit('changed')
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value =
        cause instanceof Error ? cause.message : 'No pudimos cambiar el estado de la cuenta.'
  } finally {
    saving.value = false
  }
}
onMounted(load)
watch(() => props.refreshKey, load)
onUnmounted(() => abort.abort())
</script>

<template>
  <section class="accounts-section" :aria-label="`Cuentas de ${workspace.name}`">
    <div class="section-heading">
      <div>
        <h2>{{ workspace.name }} · Cuentas</h2>
        <small>Moneda base: {{ workspace.base_currency }}</small>
      </div>
      <button
        v-if="canWrite && loaded && !formOpen"
        type="button"
        :disabled="saving"
        @click="open(null)"
      >
        <Plus :size="18" aria-hidden="true" /> Nueva cuenta
      </button>
    </div>
    <p v-if="loading" role="status">Cargando cuentas…</p>
    <div v-if="error" role="alert" class="form-error">
      <p>{{ error }}</p>
      <button v-if="!formOpen" type="button" :disabled="loading" @click="load">Reintentar</button>
    </div>
    <p v-if="message" role="status">{{ message }}</p>
    <AccountForm
      v-if="formOpen"
      :key="editing?.id ?? operationId"
      :account="editing"
      :busy="saving"
      :default-currency="workspace.base_currency"
      @save="save"
      @cancel="cancel"
    />
    <template v-if="loaded">
      <label class="archive-filter"
        >Estado de las cuentas<select v-model="status" :disabled="saving || formOpen">
          <option value="active">Activas</option>
          <option value="archived">Archivadas</option>
          <option value="all">Todas</option>
        </select></label
      >
      <div v-if="totals.length" class="account-totals">
        <span v-for="total in totals" :key="total.currency"
          >Total incluido (activas y archivadas): <strong>{{ total.formatted }}</strong></span
        >
      </div>
      <p v-if="!accounts.length && !loading">
        Aún no tienes cuentas. Agrega efectivo, un banco o una tarjeta para empezar.
      </p>
      <p v-else-if="!visible.length">No hay cuentas para este estado.</p>
      <ul v-else class="account-list">
        <li v-for="account in visible" :key="account.id" class="account-card">
          <component :is="icons[account.kind] ?? Wallet" :size="24" aria-hidden="true" />
          <div class="account-detail">
            <h3>{{ account.name }}</h3>
            <span v-if="account.archived_at" class="archive-badge">Archivada</span>
            <small
              >{{ accountKinds[account.kind] ?? account.kind
              }}<template v-if="!account.include_in_total"> · Excluida del total</template></small
            ><strong
              class="account-balance"
              :class="{ 'negative-balance': BigInt(account.balance_minor) < 0n }"
              >{{ formatMoney(account.balance_minor, account.currency) }}</strong
            >
          </div>
          <button
            v-if="canWrite && !account.archived_at"
            type="button"
            class="secondary-button"
            :disabled="formOpen || saving"
            :aria-label="`Editar ${account.name}`"
            @click="open(account)"
          >
            <Pencil :size="18" aria-hidden="true" /><span>Editar</span>
          </button>
          <button
            v-if="canWrite"
            type="button"
            class="secondary-button"
            :disabled="formOpen || saving"
            :aria-label="`${account.archived_at ? 'Restaurar' : 'Archivar'} cuenta ${account.name}`"
            @click="changeArchive(account)"
          >
            <component
              :is="account.archived_at ? ArchiveRestore : Archive"
              :size="18"
              aria-hidden="true"
            />{{ account.archived_at ? 'Restaurar' : 'Archivar' }}
          </button>
        </li>
      </ul>
    </template>
    <p v-if="!canWrite" class="form-hint">Tienes acceso de lectura a este espacio.</p>
  </section>
</template>
