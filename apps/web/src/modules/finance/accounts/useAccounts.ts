import { computed, onUnmounted, ref, shallowRef, watch, type ComputedRef } from 'vue'
import type { AccountDraft } from '../../../components/AccountSheet.vue'
import { useHideBalances } from '../../../composables/useHideBalances'
import {
  createAccount,
  listAccounts,
  setAccountArchived,
  updateAccount,
  type Account,
  type AccountChanges,
  type NewAccount,
} from '../../../lib/accounts'
import { ApiError } from '../../../lib/api'
import { formatAmount } from '../../../lib/money'
import { addReviewed, reviewed } from '../../../lib/reviewed'
import { useConfirm } from '../../../stores/confirm'
import { useToastStore } from '../../../stores/toasts'
import { useUiStore } from '../../../stores/ui'
import type { Workspace } from '../workspace'

type Attempt =
  { account: null; data: NewAccount } | { account: Account; data: AccountChanges; adjusts: boolean }

/** Las cuentas del espacio y lo que se puede hacer con ellas: crear, editar, archivar y restaurar. */
export function useAccounts(workspace: ComputedRef<Workspace | null>) {
  const ui = useUiStore()
  const toasts = useToastStore()
  const confirm = useConfirm()
  const { hidden } = useHideBalances()
  const abort = new AbortController()

  const accounts = shallowRef<Account[]>([])
  const loaded = ref(false)
  const error = ref('')
  const busy = ref(false)
  /** Las que se dejaron como «Otra» a propósito: no se pide clasificarlas otra vez. */
  const settled = ref(reviewed('otherAccounts', workspace.value?.id ?? ''))
  const unclassified = computed(() =>
    accounts.value.filter((a) => !a.archived_at && a.kind === 'other' && !settled.value.has(a.id)),
  )

  /** `silent`: en segundo plano; si falla se conserva lo que ya se ve. */
  async function load(silent = false) {
    if (!workspace.value) return
    if (!silent) error.value = ''
    try {
      accounts.value = await listAccounts(workspace.value.id, abort.signal, 'all')
      loaded.value = true
      error.value = ''
    } catch (cause) {
      if (!abort.signal.aborted && !(silent && loaded.value))
        error.value = cause instanceof Error ? cause.message : 'No pudimos cargar las cuentas.'
    }
  }
  function put(saved: Account) {
    const known = accounts.value.some((a) => a.id === saved.id)
    accounts.value = known
      ? accounts.value.map((a) => (a.id === saved.id ? saved : a))
      : [...accounts.value, saved]
  }
  function settle(ids: string[]) {
    if (workspace.value) settled.value = addReviewed('otherAccounts', workspace.value.id, ids)
  }

  // ---------------------------------------------------------------- crear y editar
  const sheetOpen = ref(false)
  const editing = ref<Account | null>(null)
  const saveError = ref('')
  /** Lo que se envió y no se sabe si llegó: solo se puede repetir igual. */
  const attempt = shallowRef<Attempt | null>(null)
  let operationId = ''

  function openSheet(account: Account | null) {
    if (busy.value || account?.archived_at) return
    editing.value = account
    operationId = crypto.randomUUID()
    attempt.value = null
    saveError.value = ''
    sheetOpen.value = true
  }

  function build(draft: AccountDraft): Attempt {
    const { currency, openingBalanceMinor, balanceMinor, ...changes } = draft
    const account = editing.value
    if (!account)
      return { account, data: { ...changes, currency, openingBalanceMinor, operationId } }
    const adjusts = balanceMinor !== undefined && balanceMinor !== account.balance_minor
    return {
      account,
      adjusts,
      data: adjusts
        ? {
            ...changes,
            balanceMinor,
            expectedBalanceMinor: account.balance_minor,
            adjustmentOperationId: operationId,
          }
        : changes,
    }
  }

  /** Devuelve la cuenta guardada; nada si no se pudo (el motivo queda en `saveError`). */
  async function save(draft: AccountDraft, kindChosen: boolean): Promise<Account | null> {
    if (busy.value || !workspace.value) return null
    const sent = (attempt.value ??= build(draft))
    const ws = workspace.value.id
    busy.value = true
    saveError.value = ''
    try {
      const saved = sent.account
        ? await updateAccount(ws, sent.account.id, sent.data, abort.signal)
        : await createAccount(ws, sent.data as NewAccount, abort.signal)
      attempt.value = null
      put(saved)
      // Elegir «Otra» es una respuesta: no se vuelve a pedir que la clasifique.
      if (saved.kind === 'other' && (!sent.account || kindChosen)) settle([saved.id])
      sheetOpen.value = false
      toasts.info(sent.account ? 'Cuenta actualizada.' : 'Cuenta creada.')
      ui.notifyChanged()
      return saved
    } catch (cause) {
      if (abort.signal.aborted) return null
      const status = cause instanceof ApiError ? cause.status : 0
      if (sent.account && sent.adjusts && status === 409) {
        await reread(sent.account.id)
        return null
      }
      // Un rechazo claro deja corregir; sin respuesta, o si ese intento ya existe, solo se repite.
      if (status >= 400 && status < 500 && status !== 409) attempt.value = null
      saveError.value =
        cause instanceof Error ? cause.message : 'No pudimos confirmar el guardado. Reinténtalo.'
      return null
    } finally {
      busy.value = false
    }
  }

  /**
   * El saldo ya no es el que se vio al abrir (se movió desde otro lado): se lee el nuevo y se deja lo
   * escrito tal cual. El siguiente intento es otro ajuste, con su propio identificador.
   */
  async function reread(id: string) {
    operationId = crypto.randomUUID()
    attempt.value = null
    try {
      accounts.value = await listAccounts(workspace.value!.id, abort.signal, 'all')
    } catch {
      if (!abort.signal.aborted)
        saveError.value =
          'El saldo cambió mientras editabas y no pudimos leer el nuevo. Guarda otra vez para volver a leerlo.'
      return
    }
    const fresh = accounts.value.find((a) => a.id === id && !a.archived_at)
    if (!fresh) {
      saveError.value = 'Esta cuenta ya no está abierta. Cierra y revisa la lista.'
      return
    }
    editing.value = fresh
    saveError.value = hidden.value
      ? 'El saldo cambió mientras editabas. Revísalo y guarda otra vez.'
      : `El saldo cambió mientras editabas y ahora es ${formatAmount(fresh.balance_minor, fresh.currency)}. Revisa el ajuste y guarda otra vez.`
  }

  // ---------------------------------------------------------------- archivar
  async function setArchived(account: Account, archive: boolean) {
    if (busy.value || !workspace.value) return
    busy.value = true
    try {
      const saved = await setAccountArchived(workspace.value.id, account.id, archive, abort.signal)
      put(saved)
      if (archive)
        toasts.info('Cuenta archivada.', {
          actionLabel: 'Deshacer',
          onAction: () => void setArchived(saved, false),
        })
      else toasts.info('Cuenta restaurada.')
    } catch (cause) {
      if (abort.signal.aborted) return
      toasts.error(
        cause instanceof Error
          ? cause.message
          : `No pudimos ${archive ? 'archivarla' : 'restaurarla'}. Inténtalo de nuevo.`,
      )
    } finally {
      busy.value = false
      // Aunque fallara: el servidor pudo archivarla.
      ui.notifyChanged()
    }
  }
  async function archive(account: Account) {
    const kept = 'Se conserva su historial y deja de ofrecerse al registrar.'
    const counts = account.include_in_total && BigInt(account.balance_minor) !== 0n
    const amount = hidden.value
      ? ''
      : ` de ${formatAmount(account.balance_minor, account.currency)}`
    const ok = await confirm({
      title: `¿Archivar «${account.name}»?`,
      message: counts ? `${kept} Su saldo${amount} seguirá contando en tu total.` : kept,
      confirmLabel: 'Archivar',
      tone: 'danger',
    })
    if (ok) await setArchived(account, true)
  }

  watch(
    () => ui.dataVersion,
    () => void load(true),
  )
  onUnmounted(() => abort.abort())
  return {
    accounts,
    loaded,
    error,
    busy,
    unclassified,
    load,
    put,
    settle,
    sheetOpen,
    editing,
    saveError,
    unsure: computed(() => attempt.value !== null && !busy.value),
    openSheet,
    save,
    archive,
    restore: (account: Account) => setArchived(account, false),
  }
}
