<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { Archive, ArchiveRestore, Eye, EyeOff, Pencil, Plus } from '@lucide/vue'
import {
  createAccount,
  listAccounts,
  setAccountArchived,
  updateAccount,
  type Account,
} from '../../../lib/accounts'
import { accountKindStyle } from '../../../lib/accountStyle'
import { formatAmount } from '../../../lib/money'
import { useHideBalances } from '../../../composables/useHideBalances'
import { useConfirm } from '../../../stores/confirm'
import { useToastStore } from '../../../stores/toasts'
import { useUiStore } from '../../../stores/ui'
import AccountDot from '../../../components/AccountDot.vue'
import AccountSheet, { type AccountDraft } from '../../../components/AccountSheet.vue'
import EmptyState from '../../../components/ui/EmptyState.vue'
import RowMenu from '../../../components/ui/RowMenu.vue'
import { useWorkspace } from '../workspace'

const workspace = useWorkspace()
const ui = useUiStore()
const toasts = useToastStore()
const confirm = useConfirm()
const { hidden, toggle } = useHideBalances()
const abort = new AbortController()

const accounts = ref<Account[]>([])
const loading = ref(true)
const loaded = ref(false)
const error = ref('')
const view = ref<'active' | 'archived'>('active')
const sheetOpen = ref(false)
const editing = ref<Account | null>(null)
const saving = ref(false)
const saveError = ref('')
/** Identifica el intento de crear: si la respuesta es dudosa, reintentar no duplica la cuenta. */
let operationId = crypto.randomUUID()

const canWrite = computed(() => ['owner', 'admin', 'member'].includes(workspace.value?.role ?? ''))
const active = computed(() => accounts.value.filter((a) => !a.archived_at))
const archived = computed(() => accounts.value.filter((a) => !!a.archived_at))
const shown = computed(() => (view.value === 'active' ? active.value : archived.value))
// La misma suma que «Inicio»: solo cuentas activas incluidas en el total, cada moneda por separado.
const totals = computed(() => {
  const sums = new Map<string, bigint>()
  for (const account of active.value)
    if (account.include_in_total)
      sums.set(account.currency, (sums.get(account.currency) ?? 0n) + BigInt(account.balance_minor))
  return [...sums].map(([currency, minor]) => ({ currency, minor }))
})

const money = (account: Account) =>
  hidden.value ? '••••' : formatAmount(account.balance_minor, account.currency)
const subtitle = (account: Account) =>
  [
    accountKindStyle(account.kind).label,
    account.currency,
    account.include_in_total ? null : 'Fuera del total',
    account.archived_at ? 'Archivada' : null,
  ]
    .filter(Boolean)
    .join(' · ')
const menuItems = (account: Account) => [
  ...(account.archived_at ? [] : [{ id: 'edit', label: 'Editar', icon: Pencil }]),
  account.archived_at
    ? { id: 'restore', label: 'Restaurar', icon: ArchiveRestore }
    : { id: 'archive', label: 'Archivar', icon: Archive },
]

/** `silent`: actualización en segundo plano; si falla se conserva lo que ya se ve. */
async function load(silent = false) {
  if (!workspace.value) return
  if (!silent) {
    loading.value = true
    error.value = ''
  }
  try {
    accounts.value = await listAccounts(workspace.value.id, abort.signal, 'all')
    loaded.value = true
    error.value = ''
  } catch (cause) {
    if (!abort.signal.aborted && !(silent && loaded.value))
      error.value = cause instanceof Error ? cause.message : 'No pudimos cargar las cuentas.'
  } finally {
    loading.value = false
  }
}

function openSheet(account: Account | null) {
  if (!canWrite.value || saving.value || account?.archived_at) return
  editing.value = account
  operationId = crypto.randomUUID()
  saveError.value = ''
  sheetOpen.value = true
}

async function save(data: AccountDraft) {
  if (saving.value || !workspace.value) return
  saving.value = true
  saveError.value = ''
  try {
    const changes = {
      name: data.name,
      kind: data.kind,
      color: data.color,
      icon: data.icon,
      includeInTotal: data.includeInTotal,
      ...(editing.value && data.balanceMinor !== editing.value.balance_minor
        ? { balanceMinor: data.balanceMinor, expectedBalanceMinor: editing.value.balance_minor, adjustmentOperationId: operationId }
        : {}),
    }
    const wasEditing = editing.value
    const saved = wasEditing
      ? await updateAccount(workspace.value.id, wasEditing.id, changes, abort.signal)
      : await createAccount(workspace.value.id, { ...data, operationId }, abort.signal)
    const index = accounts.value.findIndex((a) => a.id === saved.id)
    if (index < 0) accounts.value = [...accounts.value, saved]
    else accounts.value = accounts.value.map((a) => (a.id === saved.id ? saved : a))
    view.value = 'active'
    sheetOpen.value = false
    toasts.info(wasEditing ? 'Cuenta actualizada.' : 'Cuenta creada.')
    ui.notifyChanged()
  } catch (cause) {
    if (!abort.signal.aborted)
      saveError.value =
        cause instanceof Error
          ? cause.message
          : 'No pudimos guardar. Reintenta sin cambiar los datos.'
  } finally {
    saving.value = false
  }
}

async function setArchived(account: Account, archive: boolean) {
  if (saving.value || !workspace.value || !canWrite.value) return
  saving.value = true
  try {
    const saved = await setAccountArchived(workspace.value.id, account.id, archive, abort.signal)
    accounts.value = accounts.value.map((a) => (a.id === saved.id ? saved : a))
    if (archive)
      toasts.info('Cuenta archivada.', {
        actionLabel: 'Deshacer',
        onAction: () => void setArchived(saved, false),
      })
    else toasts.info('Cuenta restaurada.')
    ui.notifyChanged()
  } catch (cause) {
    toasts.error(
      cause instanceof Error ? cause.message : 'No pudimos cambiar el estado de la cuenta.',
    )
  } finally {
    saving.value = false
  }
}

async function onMenu(account: Account, id: string) {
  if (id === 'edit') return openSheet(account)
  if (id === 'restore') return void setArchived(account, false)
  const ok = await confirm({
    title: `¿Archivar «${account.name}»?`,
    message:
      'Su saldo y su historial se conservan, pero dejará de ofrecerse en los movimientos nuevos. Puedes restaurarla cuando quieras.',
    confirmLabel: 'Archivar',
    tone: 'danger',
  })
  if (ok) await setArchived(account, true)
}

onMounted(() => void load())
onUnmounted(() => abort.abort())
watch(
  () => ui.dataVersion,
  () => void load(true),
)
</script>

<template>
  <section class="page">
    <header class="page-head">
      <div>
        <h1>Cuentas</h1>
        <p v-if="workspace" class="muted">
          {{ workspace.name }} · Moneda base {{ workspace.base_currency }}
        </p>
      </div>
      <button
        v-if="canWrite && loaded"
        type="button"
        class="btn btn-primary"
        :disabled="saving"
        @click="openSheet(null)"
      >
        <Plus :size="18" aria-hidden="true" /> Nueva cuenta
      </button>
    </header>

    <div v-if="error" class="notice-error" role="alert">
      <p>{{ error }}</p>
      <button type="button" class="btn btn-outline btn-small" @click="load()">Reintentar</button>
    </div>

    <div
      v-if="loading && !loaded"
      class="skeleton-list"
      role="status"
      aria-label="Cargando cuentas"
    >
      <div v-for="n in 3" :key="n" class="skeleton-row" aria-hidden="true">
        <span class="skeleton" style="width: 40px; height: 40px" />
        <span class="skeleton-lines">
          <span class="skeleton" :style="{ width: `${110 + n * 20}px`, height: '14px' }" />
          <span class="skeleton" style="width: 150px; height: 10px" />
        </span>
        <span class="skeleton" style="width: 80px; height: 14px" />
      </div>
    </div>

    <template v-else-if="loaded">
      <section v-if="totals.length" class="account-totals" aria-label="Total por moneda">
        <div class="totals-head">
          <span class="muted">Total</span>
          <button
            type="button"
            class="icon-button small"
            :aria-label="hidden ? 'Mostrar saldos' : 'Ocultar saldos'"
            @click="toggle"
          >
            <component :is="hidden ? EyeOff : Eye" :size="18" aria-hidden="true" />
          </button>
        </div>
        <p v-for="total in totals" :key="total.currency" class="total-line tabular">
          <strong :class="{ 'is-negative': total.minor < 0n && !hidden }">{{
            hidden ? '••••' : formatAmount(total.minor, total.currency)
          }}</strong>
          <span class="muted">{{ total.currency }}</span>
        </p>
        <p class="muted small">Suma de las cuentas activas incluidas en el total.</p>
      </section>

      <div v-if="accounts.length" class="chip-row" role="group" aria-label="Mostrar cuentas">
        <button
          type="button"
          class="chip"
          :class="{ 'is-selected': view === 'active' }"
          :aria-pressed="view === 'active'"
          @click="view = 'active'"
        >
          Activas · {{ active.length }}
        </button>
        <button
          type="button"
          class="chip"
          :class="{ 'is-selected': view === 'archived' }"
          :aria-pressed="view === 'archived'"
          @click="view = 'archived'"
        >
          Archivadas · {{ archived.length }}
        </button>
      </div>

      <EmptyState
        v-if="!accounts.length"
        title="Crea tu primera cuenta"
        message="Una cuenta es donde está tu dinero: efectivo, una cuenta de banco o una tarjeta. Con ella ya puedes registrar movimientos."
      >
        <button v-if="canWrite" type="button" class="btn btn-primary" @click="openSheet(null)">
          Crear mi primera cuenta
        </button>
      </EmptyState>
      <EmptyState
        v-else-if="!shown.length"
        compact
        :title="view === 'archived' ? 'No hay cuentas archivadas' : 'No hay cuentas activas'"
        message="Archivar conserva el historial y los saldos; la cuenta deja de ofrecerse en los movimientos nuevos."
      />

      <ul v-else class="account-list">
        <li v-for="account in shown" :key="account.id" class="account-row">
          <component
            :is="canWrite && !account.archived_at ? 'button' : 'div'"
            class="account-main"
            :class="{ 'is-archived': account.archived_at }"
            v-bind="canWrite && !account.archived_at ? { type: 'button' } : {}"
            @click="canWrite && !account.archived_at && openSheet(account)"
          >
            <AccountDot :kind="account.kind" :icon="account.icon" :color="account.color" />
            <span class="movement-text">
              <span class="movement-title">{{ account.name }}</span>
              <span class="movement-sub">{{ subtitle(account) }}</span>
            </span>
            <span
              class="movement-amount tabular"
              :class="{ 'is-negative': BigInt(account.balance_minor) < 0n && !hidden }"
              >{{ money(account) }}</span
            >
          </component>
          <RowMenu
            v-if="canWrite"
            :label="`Acciones de ${account.name}`"
            :items="menuItems(account)"
            :disabled="saving"
            @select="(id) => onMenu(account, id)"
          />
        </li>
      </ul>
      <p v-if="accounts.length" class="muted small">
        Archivar conserva el historial y los saldos. Las cuentas archivadas no se ofrecen para
        movimientos nuevos.
      </p>
      <p v-if="!canWrite" class="muted small">Tienes acceso de lectura a este espacio.</p>
    </template>

    <AccountSheet
      v-if="workspace"
      v-model:open="sheetOpen"
      :account="editing"
      :busy="saving"
      :default-currency="workspace.base_currency"
      :error="saveError"
      @save="save"
    />
  </section>
</template>
