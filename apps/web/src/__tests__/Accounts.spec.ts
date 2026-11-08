import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { computed, defineComponent, h } from 'vue'
import type { Account, AccountChanges, NewAccount } from '../lib/accounts'
import AccountsView from '../modules/finance/accounts/AccountsView.vue'
import { workspaceKey } from '../modules/finance/workspace'
import ConfirmDialog from '../components/ui/ConfirmDialog.vue'
import ToastRegion from '../components/ui/ToastRegion.vue'
import { useToastStore } from '../stores/toasts'
import { useUiStore } from '../stores/ui'

const mocks = vi.hoisted(() => ({
  listAccounts: vi.fn<(ws: string, signal?: AbortSignal, status?: string) => Promise<Account[]>>(),
  createAccount: vi.fn<(ws: string, data: NewAccount, signal?: AbortSignal) => Promise<Account>>(),
  updateAccount:
    vi.fn<
      (ws: string, id: string, data: AccountChanges, signal?: AbortSignal) => Promise<Account>
    >(),
  setAccountArchived:
    vi.fn<(ws: string, id: string, archived: boolean, signal?: AbortSignal) => Promise<Account>>(),
}))
vi.mock('../lib/accounts', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/accounts')>()),
  ...mocks,
}))

const owner = { id: 'ws', name: 'Personal', base_currency: 'HNL', role: 'owner' }
const cash: Account = {
  id: 'cash',
  workspace_id: 'ws',
  name: 'Efectivo',
  kind: 'cash',
  currency: 'HNL',
  include_in_total: true,
  balance_minor: '12345',
  archived_at: null,
}

let wrapper: VueWrapper | undefined
async function mountView(workspace = owner) {
  wrapper = mount(
    defineComponent({ setup: () => () => [h(AccountsView), h(ConfirmDialog), h(ToastRegion)] }),
    {
      attachTo: document.body,
      global: { provide: { [workspaceKey as symbol]: computed(() => workspace) } },
    },
  )
  await flushPromises()
  return wrapper
}
const body = () => document.body
const text = () => body().textContent ?? ''
const click = async (label: string | RegExp, scope: ParentNode = body()) => {
  const node = [...scope.querySelectorAll<HTMLElement>('button, a, [role="menuitem"]')].find((n) =>
    typeof label === 'string' ? n.textContent?.trim() === label : label.test(n.textContent ?? ''),
  )
  if (!node) throw new Error(`No hay un botón «${String(label)}»`)
  node.click()
  await flushPromises()
}
const field = (selector: string) => body().querySelector<HTMLInputElement>(selector)!
async function type(selector: string, value: string) {
  const input = field(selector)
  input.value = value
  input.dispatchEvent(new Event('input', { bubbles: true }))
  await flushPromises()
}
const submit = async () => {
  body()
    .querySelector('.sheet form')!
    .dispatchEvent(new Event('submit', { cancelable: true }))
  await flushPromises()
}
/** Abre el menú «⋯» de una fila (Reka lo abre con el teclado, no con un clic). */
async function openMenu(name: string) {
  const trigger = body().querySelector<HTMLElement>(`[aria-label="Acciones de ${name}"]`)!
  trigger.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true }))
  await flushPromises()
}

beforeEach(() => {
  setActivePinia(createPinia())
  vi.clearAllMocks()
  localStorage.clear()
  mocks.listAccounts.mockResolvedValue([cash])
  mocks.createAccount.mockResolvedValue(cash)
  mocks.updateAccount.mockResolvedValue({ ...cash, name: 'Cartera' })
  mocks.setAccountArchived.mockResolvedValue({ ...cash, archived_at: '2026-10-09T12:00:00Z' })
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
})

describe('Cuentas', () => {
  it('lists the accounts and totals each currency apart, without the excluded or archived ones', async () => {
    mocks.listAccounts.mockResolvedValue([
      cash,
      { ...cash, id: 'usd', name: 'Dólares', currency: 'USD', balance_minor: '-50000' },
      { ...cash, id: 'apart', name: 'Aparte', include_in_total: false, balance_minor: '99999' },
      { ...cash, id: 'old', name: 'Vieja', balance_minor: '5000', archived_at: '2026-01-01' },
    ])
    await mountView()
    expect(body().querySelectorAll('.account-row')).toHaveLength(3)
    const totals = body().querySelector('.account-totals')!.textContent!
    expect(totals).toContain('L 123.45')
    expect(totals).toContain('−$500.00')
    expect(totals).not.toContain('1,000')
    expect(text()).toContain('Fuera del total')
    expect(text()).toContain('Suma de las cuentas activas incluidas en el total.')
  })

  it('describes an account once: kind, currency and state, with the balance apart', async () => {
    await mountView()
    const row = body().querySelector('.account-row')!
    expect(row.querySelector('.movement-title')!.textContent).toBe('Efectivo')
    expect(row.querySelector('.movement-sub')!.textContent).toBe('Efectivo · HNL')
    expect(row.querySelector('.movement-amount')!.textContent).toBe('L 123.45')
  })

  it('hides every balance on request', async () => {
    await mountView()
    body().querySelector<HTMLElement>('[aria-label="Ocultar saldos"]')!.click()
    await flushPromises()
    expect(body().querySelector('.account-totals')!.textContent).toContain('••••')
    expect(body().querySelector('.movement-amount')!.textContent).toBe('••••')
    expect(text()).not.toContain('123.45')
    expect(localStorage.getItem('pisto.hideBalances')).toBe('1')
    body().querySelector<HTMLElement>('[aria-label="Mostrar saldos"]')!.click() // la preferencia es global
    await flushPromises()
    expect(text()).toContain('L 123.45')
  })

  it('guides a space without accounts to create the first one', async () => {
    mocks.listAccounts.mockResolvedValue([])
    await mountView()
    expect(text()).toContain('Crea tu primera cuenta')
    await click('Crear mi primera cuenta')
    expect(body().querySelector('.sheet-title')!.textContent).toBe('Nueva cuenta')
  })

  it('creates an account and retries with the same operation ID after a network error', async () => {
    mocks.createAccount
      .mockRejectedValueOnce(new Error('Network error'))
      .mockResolvedValueOnce(cash)
    await mountView()
    await click('Nueva cuenta')
    await type('#account-name', 'Efectivo')
    await type('#account-opening', '123.45')
    await submit()
    expect(body().querySelector('[role="alert"]')!.textContent).toContain('Network error')
    const first = mocks.createAccount.mock.calls[0]![1]
    expect(first).toMatchObject({
      name: 'Efectivo',
      kind: 'cash',
      currency: 'HNL',
      openingBalanceMinor: '12345',
      includeInTotal: true,
    })
    await submit()
    expect(mocks.createAccount.mock.calls[1]![1].operationId).toBe(first.operationId)
    expect(body().querySelector('.sheet')).toBeNull()
    expect(useToastStore().toasts.map((t) => t.message)).toContain('Cuenta creada.')
    expect(useUiStore().dataVersion).toBe(1)
  })

  it('starts a new attempt with a new operation ID each time the sheet is opened', async () => {
    await mountView()
    await click('Nueva cuenta')
    await type('#account-name', 'A')
    await submit()
    await click('Nueva cuenta')
    await type('#account-name', 'B')
    await submit()
    const ids = mocks.createAccount.mock.calls.map((call) => call[1].operationId)
    expect(new Set(ids).size).toBe(2)
  })

  it('treats an empty opening balance as zero and accepts a debt as a negative value', async () => {
    await mountView()
    await click('Nueva cuenta')
    await type('#account-name', 'Tarjeta')
    await submit()
    expect(mocks.createAccount.mock.calls[0]![1].openingBalanceMinor).toBe('0')
    await click('Nueva cuenta')
    await type('#account-name', 'Préstamo')
    await type('#account-opening', '-500.00')
    await submit()
    expect(mocks.createAccount.mock.calls[1]![1].openingBalanceMinor).toBe('-50000')
  })

  it('rejects a blank name and an invalid amount before asking the server', async () => {
    await mountView()
    await click('Nueva cuenta')
    await type('#account-name', '   ')
    await type('#account-opening', '12.345')
    await submit()
    expect(mocks.createAccount).not.toHaveBeenCalled()
    expect(field('#account-name-error')).not.toBeNull()
    expect(field('#account-name-error').textContent).toBe('Escribe un nombre para la cuenta.')
    expect(field('#account-opening-error').textContent).toContain('máximo dos decimales')
    expect(field('#account-name').getAttribute('aria-invalid')).toBe('true')
  })

  it('edits name and kind without sending currency or opening balance', async () => {
    await mountView()
    body().querySelector<HTMLElement>('button.account-main')!.click()
    await flushPromises()
    expect(body().querySelector('.sheet-title')!.textContent).toBe('Editar cuenta')
    expect(body().querySelector('#account-opening')).toBeNull()
    await type('#account-name', 'Cartera')
    await submit()
    expect(mocks.updateAccount).toHaveBeenCalledWith(
      'ws',
      'cash',
      {
        name: 'Cartera',
        kind: 'cash',
        color: '#1d7a50',
        icon: 'banknote',
        includeInTotal: true,
      },
      expect.anything(),
    )
    expect(text()).toContain('Cuenta actualizada.')
    expect(body().querySelector('.sheet')).toBeNull()
  })

  it('sends the exact target balance and stable adjustment ID when editing a balance', async () => {
    await mountView()
    body().querySelector<HTMLElement>('button.account-main')!.click()
    await flushPromises()
    expect(field('#account-balance').value).toBe('123.45')
    await type('#account-balance', '120.00')
    await submit()
    const changes = mocks.updateAccount.mock.calls[0]![2]
    expect(changes).toMatchObject({
      balanceMinor: '12000',
      expectedBalanceMinor: '12345',
      adjustmentOperationId: expect.any(String),
    })
  })

  it('supports cooperative accounts with their own color and icon', async () => {
    await mountView()
    await click('Nueva cuenta')
    await type('#account-name', 'Cooperativa Elga')
    const cooperative = field('input[name="account-kind"][value="cooperative"]')
    cooperative.click()
    field('input[name="account-color"][aria-label="Magenta"]').click()
    field('input[name="account-icon"][aria-label="Ahorro"]').click()
    await submit()
    expect(mocks.createAccount.mock.calls[0]![1]).toMatchObject({
      name: 'Cooperativa Elga',
      kind: 'cooperative',
      color: '#a9507f',
      icon: 'piggy-bank',
    })
  })

  it('asks before archiving, offers to undo, and keeps the history', async () => {
    mocks.setAccountArchived
      .mockResolvedValueOnce({ ...cash, archived_at: '2026-10-09T12:00:00Z' })
      .mockResolvedValueOnce(cash)
    await mountView()
    await openMenu('Efectivo')
    await click('Archivar')
    expect(text()).toContain('¿Archivar «Efectivo»?')
    expect(mocks.setAccountArchived).not.toHaveBeenCalled()
    await click('Volver')
    expect(mocks.setAccountArchived).not.toHaveBeenCalled()
    await openMenu('Efectivo')
    await click('Archivar')
    // El servidor ya lo tiene archivado cuando la pantalla se actualiza en segundo plano.
    mocks.listAccounts.mockResolvedValue([{ ...cash, archived_at: '2026-10-09T12:00:00Z' }])
    await click('Archivar', body().querySelector('[role="alertdialog"]') as HTMLElement)
    expect(mocks.setAccountArchived).toHaveBeenCalledWith('ws', 'cash', true, expect.anything())
    expect(body().querySelectorAll('.account-row')).toHaveLength(0)
    expect(text()).toContain('Cuenta archivada.')
    mocks.listAccounts.mockResolvedValue([cash])
    await click('Deshacer')
    expect(mocks.setAccountArchived).toHaveBeenLastCalledWith(
      'ws',
      'cash',
      false,
      expect.anything(),
    )
    expect(text()).toContain('Cuenta restaurada.')
  })

  it('restores an archived account from its own list, without editing it', async () => {
    mocks.listAccounts.mockResolvedValue([{ ...cash, archived_at: '2026-10-09T12:00:00Z' }])
    mocks.setAccountArchived.mockResolvedValue(cash)
    await mountView()
    expect(text()).toContain('No hay cuentas activas')
    await click(/Archivadas · 1/)
    expect(body().querySelector('.movement-sub')!.textContent).toContain('Archivada')
    expect(body().querySelector('button.account-main')).toBeNull()
    await openMenu('Efectivo')
    expect(
      [...body().querySelectorAll('[role="menuitem"]')].map((n) => n.textContent?.trim()),
    ).toEqual(['Restaurar'])
    await click('Restaurar')
    expect(mocks.setAccountArchived).toHaveBeenCalledWith('ws', 'cash', false, expect.anything())
  })

  it('does not show write controls to viewers', async () => {
    await mountView({ ...owner, role: 'viewer' })
    expect(text()).not.toContain('Nueva cuenta')
    expect(body().querySelector('[aria-label="Acciones de Efectivo"]')).toBeNull()
    expect(body().querySelector('button.account-main')).toBeNull()
    expect(text()).toContain('Tienes acceso de lectura')
  })

  it('reports a failure to load, with a retry, and refreshes quietly after a change', async () => {
    mocks.listAccounts.mockRejectedValueOnce(new Error('Tu sesión no es válida.'))
    await mountView()
    expect(body().querySelector('[role="alert"]')!.textContent).toContain('Tu sesión no es válida.')
    await click('Reintentar')
    expect(body().querySelectorAll('.account-row')).toHaveLength(1)
    mocks.listAccounts.mockRejectedValueOnce(new Error('Sin conexión'))
    useUiStore().notifyChanged()
    await flushPromises()
    expect(body().querySelectorAll('.account-row')).toHaveLength(1)
    expect(body().querySelector('[role="alert"]')).toBeNull()
  })
})
