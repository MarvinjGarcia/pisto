import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { computed, defineComponent, h } from 'vue'
import { createMemoryHistory, createRouter } from 'vue-router'
import type { Account, AccountChanges, NewAccount } from '../lib/accounts'
import { ApiError } from '../lib/api'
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
const lists = vi.hoisted(() => ({
  listMovements: vi.fn<typeof import('../lib/transactions').listMovements>(),
  listCategories: vi.fn<typeof import('../lib/categories').listCategories>(),
}))
vi.mock('../lib/transactions', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/transactions')>()),
  listMovements: lists.listMovements,
}))
vi.mock('../lib/categories', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/categories')>()),
  listCategories: lists.listCategories,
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
let router: ReturnType<typeof createRouter>
async function mountView(workspace = owner, path = '/dashboard/accounts') {
  router = createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/dashboard/accounts/:id?', component: { template: '<div />' } },
      { path: '/dashboard/:rest(.*)', component: { template: '<div />' } },
    ],
  })
  await router.push(path)
  wrapper = mount(
    defineComponent({ setup: () => () => [h(AccountsView), h(ConfirmDialog), h(ToastRegion)] }),
    {
      attachTo: document.body,
      global: {
        plugins: [router],
        provide: { [workspaceKey as symbol]: computed(() => workspace) },
      },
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
  // Las hojas se cargan la primera vez que se abren.
  await vi.dynamicImportSettled()
  await flushPromises()
}
const folded = () => !body().querySelector('.fold')!.classList.contains('is-open')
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
const alert = () => body().querySelector('.sheet [role="alert"]')?.textContent ?? ''
const rows = () => [...body().querySelectorAll<HTMLElement>('.account-main')]
/** Con ancho de sobra, la cuenta se abre al lado de la lista. */
const widen = () =>
  vi.stubGlobal('matchMedia', () => ({
    matches: true,
    addEventListener() {},
    removeEventListener() {},
  }))
/** Abre la cuenta y su hoja de edición. */
async function edit() {
  rows()[0]!.click()
  await flushPromises()
  await click('Editar')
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
  vi.unstubAllGlobals()
  vi.stubGlobal('scrollTo', () => {})
  lists.listMovements.mockResolvedValue({
    items: [],
    total: 0,
    limit: 20,
    offset: 0,
    summary: [],
  })
  lists.listCategories.mockResolvedValue([])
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
  it('totals what counts, archived included, and tells what you owe and the other currencies', async () => {
    mocks.listAccounts.mockResolvedValue([
      cash,
      { ...cash, id: 'card', name: 'Visa', kind: 'credit', balance_minor: '-2000' },
      { ...cash, id: 'usd', name: 'Dólares', currency: 'USD', balance_minor: '50000' },
      { ...cash, id: 'apart', name: 'Aparte', include_in_total: false, balance_minor: '99999' },
      { ...cash, id: 'old', name: 'Vieja', balance_minor: '5000', archived_at: '2026-01-01' },
    ])
    await mountView()
    const total = body().querySelector('.total-block')!
    expect(total.querySelector('.balance-figure')!.getAttribute('aria-label')).toBe(
      'Tu total L 153.45',
    )
    expect(total.textContent).toContain('Tienes L 173.45 · Debes L 20.00')
    expect(total.textContent).toContain('Además, $500.00')
    expect([...body().querySelectorAll('.list-group > h2')].map((n) => n.textContent)).toEqual([
      'Suman a tu total',
      'Aparte de tu total',
    ])
    // La tarjeta dice «Debes» y la cifra en positivo; el nombre del tipo no se repite.
    expect(rows().map((row) => row.textContent)).toEqual([
      'EfectivoL 123.45',
      'VisaTarjetaDebesL 20.00',
      'DólaresEfectivo$500.00',
      'AparteEfectivoL 999.99',
      'ViejaEfectivoL 50.00',
    ])
    expect(body().querySelector('.fold-line')!.textContent).toBe('1 archivada, aún suma L 50.00')
    expect(folded()).toBe(true)
    await click(/1 archivada/)
    expect(folded()).toBe(false)
  })

  it('hides every balance on request, debts and other currencies included', async () => {
    mocks.listAccounts.mockResolvedValue([
      cash,
      { ...cash, id: 'card', name: 'Visa', kind: 'credit', balance_minor: '-2000' },
      { ...cash, id: 'usd', name: 'Dólares', currency: 'USD', balance_minor: '50000' },
    ])
    await mountView()
    body().querySelector<HTMLElement>('[aria-label="Ocultar saldos"]')!.click()
    await flushPromises()
    try {
      expect(rows().map((row) => row.textContent)).toEqual([
        'Efectivo••••',
        'VisaTarjeta••••',
        'DólaresEfectivo••••',
      ])
      expect(text()).not.toMatch(/Debes|Además|\d\.\d\d/)
    } finally {
      body().querySelector<HTMLElement>('[aria-label="Mostrar saldos"]')!.click() // es global
    }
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

  it('opens an account in its own page: card, month, movements and shortcuts', async () => {
    mocks.listAccounts.mockResolvedValue([
      { ...cash, kind: 'bank', name: 'Atlántida', balance_minor: '7500' },
      { ...cash, id: 'other', name: 'Caja', balance_minor: '2500' },
    ])
    lists.listMovements.mockImplementation((_ws, filters) =>
      Promise.resolve({
        items: filters.from
          ? []
          : [
              {
                id: 'm1',
                deleted_at: null,
                kind: 'expense' as const,
                category_id: null,
                category_name: 'Comida',
                occurred_at: '2026-10-08T12:00:00Z',
                note: 'Baleadas',
                entries: [
                  {
                    account_id: 'cash',
                    account_name: 'Atlántida',
                    currency: 'HNL',
                    amount_minor: '-4000',
                  },
                ],
              },
            ],
        total: 1,
        limit: filters.limit ?? 20,
        offset: 0,
        summary: [{ currency: 'HNL', income_minor: '9000', expense_minor: '-4000' }],
      } as Awaited<ReturnType<typeof lists.listMovements>>),
    )
    await mountView()
    rows()[0]!.click()
    await flushPromises()
    expect(router.currentRoute.value.path).toBe('/dashboard/accounts/cash')
    expect(rows()).toHaveLength(0)
    expect(body().querySelector('h1')!.textContent).toBe('Atlántida')
    expect(body().querySelector('.card-foot')!.textContent).toBe('Banco · 75 % de todo tu dinero')
    expect(body().querySelector('.detail-flow')!.textContent).toMatch(
      /Entró en \S+\+L 90\.00Salió en \S+−L 40\.00/,
    )
    expect(body().querySelector('.movement-row')!.textContent).toContain('Baleadas')
    const start = vi.spyOn(useUiStore(), 'startMovement')
    await click('Registrar')
    expect(start).toHaveBeenLastCalledWith({ kind: 'expense', accountId: 'cash' })
    await click('Transferir')
    expect(start).toHaveBeenLastCalledWith({ kind: 'transfer', accountId: 'cash' })
    const links = [...body().querySelectorAll('.detail a')].map((a) => a.getAttribute('href'))
    expect(links).toEqual([
      '/dashboard/accounts',
      '/dashboard/statistics?accountId=cash',
      '/dashboard/transactions?accountId=cash',
    ])
  })

  it('shows the account beside the list when there is room, and switches without piling history', async () => {
    widen()
    mocks.listAccounts.mockResolvedValue([cash, { ...cash, id: 'b', name: 'Caja' }])
    await mountView()
    expect(body().querySelector('.split-panel h2')!.textContent).toBe('Efectivo')
    expect(rows()[0]!.getAttribute('aria-current')).toBe('true')
    const push = vi.spyOn(router, 'push')
    rows()[1]!.click()
    await flushPromises()
    expect(body().querySelector('.split-panel h2')!.textContent).toBe('Caja')
    rows()[0]!.click()
    await flushPromises()
    expect(router.currentRoute.value.path).toBe('/dashboard/accounts/cash')
    expect(push).toHaveBeenCalledTimes(1)
  })

  it('goes back to the list when the account of the address does not exist', async () => {
    await mountView(owner, '/dashboard/accounts/nope')
    await flushPromises()
    expect(router.currentRoute.value.path).toBe('/dashboard/accounts')
    expect(rows()).toHaveLength(1)
  })

  it('creates an account and, if the answer is lost, only repeats the same attempt', async () => {
    mocks.createAccount
      .mockRejectedValueOnce(new Error('Network error'))
      .mockResolvedValueOnce(cash)
    await mountView()
    await click('Nueva cuenta')
    await type('#account-name', 'Efectivo')
    await type('#account-balance', '123.45')
    await submit()
    expect(alert()).toContain('Network error')
    const first = mocks.createAccount.mock.calls[0]![1]
    expect(first).toMatchObject({
      name: 'Efectivo',
      kind: 'cash',
      currency: 'HNL',
      cardDesign: 'plain',
      openingBalanceMinor: '12345',
      includeInTotal: true,
    })
    expect(field('#account-name').disabled).toBe(true)
    await click('Reintentar guardado')
    expect(mocks.createAccount.mock.calls[1]![1]).toEqual(first)
    expect(body().querySelector('.sheet')).toBeNull()
    expect(useToastStore().toasts.map((t) => t.message)).toContain('Cuenta creada.')
    expect(useUiStore().dataVersion).toBe(1)
    expect(router.currentRoute.value.path).toBe('/dashboard/accounts/cash')
  })

  it('lets a rejected account be corrected, and each opening is another attempt', async () => {
    mocks.createAccount.mockRejectedValueOnce(new ApiError('Revisa los datos.', 400))
    widen()
    await mountView()
    await click('Nueva cuenta')
    await type('#account-name', 'A')
    await submit()
    expect(field('#account-name').disabled).toBe(false)
    await type('#account-name', 'B')
    await submit()
    await click('Nueva cuenta')
    await type('#account-name', 'C')
    await submit()
    const sent = mocks.createAccount.mock.calls.map((call) => call[1])
    expect(sent.map((data) => data.name)).toEqual(['A', 'B', 'C'])
    expect(sent[2]!.operationId).not.toBe(sent[1]!.operationId)
  })

  it('proposes the kind from the name, and asks how much is owed on a credit card', async () => {
    await mountView()
    await click('Nueva cuenta')
    expect(text()).toContain('¿Cuánto hay hoy?')
    await type('#account-name', 'Visa Promerica')
    expect(field('input[name="account-kind"][value="credit"]').checked).toBe(true)
    expect(text()).toContain('¿Cuánto debes hoy?')
    await type('#account-balance', '500')
    // La tarjeta se va pintando con lo que se escribe.
    const card = body().querySelector('.account-preview .account-card')!.textContent
    expect(card).toContain('Visa Promerica')
    expect(card).toContain('DebesL500.00')
    // Elegido a mano, el nombre ya no lo cambia.
    field('input[name="account-kind"][value="bank"]').click()
    await flushPromises()
    await type('#account-name', 'Visa')
    expect(field('input[name="account-kind"][value="bank"]').checked).toBe(true)
    await click('Está en negativo')
    expect(text()).toContain('¿De cuánto es el saldo negativo?')
    await submit()
    expect(mocks.createAccount.mock.calls[0]![1]).toMatchObject({
      kind: 'bank',
      icon: 'landmark',
      openingBalanceMinor: '-50000',
    })
  })

  it('treats an empty opening balance as zero and rejects a blank name', async () => {
    await mountView()
    await click('Nueva cuenta')
    await type('#account-name', '   ')
    await submit()
    expect(mocks.createAccount).not.toHaveBeenCalled()
    expect(field('#account-name-error').textContent).toBe('Escribe un nombre para la cuenta.')
    expect(field('#account-name').getAttribute('aria-invalid')).toBe('true')
    await type('#account-name', 'Caja')
    await submit()
    expect(mocks.createAccount.mock.calls[0]![1].openingBalanceMinor).toBe('0')
  })

  it('chooses color, background and icon in the design side of the sheet', async () => {
    await mountView()
    await click('Nueva cuenta')
    await type('#account-name', 'Cooperativa Elga')
    await click('Diseño')
    field('input[name="account-color"][aria-label="Ciruela"]').click()
    field('input[name="account-design"][value="waves"]').click()
    field('input[name="account-icon"][aria-label="Ahorro"]').click()
    await flushPromises()
    await click('Listo')
    expect(field('#account-name').value).toBe('Cooperativa Elga')
    await submit()
    expect(mocks.createAccount.mock.calls[0]![1]).toMatchObject({
      kind: 'cooperative',
      color: '#8e2f5a',
      cardDesign: 'waves',
      icon: 'piggy-bank',
    })
  })

  it('opens the sheet when asked from the address, once', async () => {
    await mountView(owner, '/dashboard/accounts?create=1')
    await vi.dynamicImportSettled()
    await flushPromises()
    expect(body().querySelector('.sheet-title')!.textContent).toBe('Nueva cuenta')
    expect(router.currentRoute.value.query).toEqual({})
  })

  it('asks before losing what was typed', async () => {
    await mountView()
    await click('Nueva cuenta')
    await click('Cancelar')
    expect(body().querySelector('.sheet')).toBeNull()
    await click('Nueva cuenta')
    await type('#account-name', 'Caja')
    await click('Cancelar')
    expect(text()).toContain('La cuenta aún no se ha guardado.')
    await click('Seguir aquí')
    expect(field('#account-name').value).toBe('Caja')
    await click('Cancelar')
    await click('Descartar')
    expect(body().querySelector('.sheet')).toBeNull()
  })

  it('edits an account without sending currency, opening balance or an untouched balance', async () => {
    await mountView()
    await edit()
    expect(body().querySelector('.sheet-title')!.textContent).toBe('Editar cuenta')
    expect(body().querySelector('input[name="account-currency"]')).toBeNull()
    await type('#account-name', 'Cartera')
    await submit()
    expect(mocks.updateAccount).toHaveBeenCalledWith(
      'ws',
      'cash',
      {
        name: 'Cartera',
        kind: 'cash',
        color: '#2e7d4f',
        icon: 'banknote',
        cardDesign: 'plain',
        includeInTotal: true,
      },
      expect.anything(),
    )
    expect(text()).toContain('Cuenta actualizada.')
    expect(body().querySelector('.sheet')).toBeNull()
  })

  it('says how much the adjustment is before saving a new balance', async () => {
    await mountView()
    await edit()
    expect(field('#account-balance').value).toBe('123.45')
    expect(text()).toContain('Si lo cambias, la diferencia se anota como un ajuste.')
    await type('#account-balance', '120.00')
    expect(text()).toContain('Al guardar se anota un ajuste de −L 3.45, como gasto.')
    await type('#account-balance', '')
    await submit()
    expect(alert()).toBe('Escribe cuánto hay. Si no hay nada, pon 0.')
    await type('#account-balance', '120.00')
    await submit()
    expect(mocks.updateAccount.mock.calls[0]![2]).toMatchObject({
      balanceMinor: '12000',
      expectedBalanceMinor: '12345',
      adjustmentOperationId: expect.any(String),
    })
  })

  it('re-reads a balance that changed elsewhere, keeps what was typed and can save again', async () => {
    mocks.updateAccount.mockRejectedValueOnce(new ApiError('Este intento ya se guardó…', 409))
    await mountView()
    await edit()
    await type('#account-balance', '120.00')
    mocks.listAccounts.mockResolvedValue([{ ...cash, balance_minor: '20000' }])
    await submit()
    expect(alert()).toContain('El saldo cambió mientras editabas y ahora es L 200.00.')
    expect(field('#account-balance').value).toBe('120.00')
    expect(text()).toContain('un ajuste de −L 80.00')
    await submit()
    const [first, second] = mocks.updateAccount.mock.calls.map((call) => call[2])
    expect(first!.expectedBalanceMinor).toBe('12345')
    expect(second).toMatchObject({ balanceMinor: '12000', expectedBalanceMinor: '20000' })
    expect(second!.adjustmentOperationId).not.toBe(first!.adjustmentOperationId)
    expect(body().querySelector('.sheet')).toBeNull()
  })

  it('says so when the new balance cannot be read, and reads it on the next try', async () => {
    mocks.updateAccount.mockRejectedValue(new ApiError('Conflicto', 409))
    await mountView()
    await edit()
    await type('#account-balance', '120.00')
    mocks.listAccounts.mockRejectedValueOnce(new Error('Sin conexión'))
    await submit()
    expect(alert()).toContain('no pudimos leer el nuevo')
    mocks.listAccounts.mockResolvedValue([{ ...cash, balance_minor: '20000' }])
    await submit()
    expect(alert()).toContain('L 200.00')
  })

  it('does not show the balance while editing if balances are hidden, and empty keeps it', async () => {
    await mountView()
    body().querySelector<HTMLElement>('[aria-label="Ocultar saldos"]')!.click()
    try {
      await flushPromises()
      await edit()
      expect(field('#account-balance').value).toBe('')
      expect(text()).toContain('Déjalo vacío para no cambiarlo.')
      await type('#account-name', 'Cartera')
      await submit()
      const changes = mocks.updateAccount.mock.calls[0]![2]
      expect(changes.name).toBe('Cartera')
      expect(changes).not.toHaveProperty('balanceMinor')
    } finally {
      await router.push('/dashboard/accounts')
      await flushPromises()
      body().querySelector<HTMLElement>('[aria-label="Mostrar saldos"]')!.click() // es global
    }
  })

  it('asks before archiving, says what happens to its balance and offers to undo', async () => {
    mocks.setAccountArchived
      .mockResolvedValueOnce({ ...cash, archived_at: '2026-10-09T12:00:00Z' })
      .mockResolvedValueOnce(cash)
    await mountView(owner, '/dashboard/accounts/cash')
    await openMenu('Efectivo')
    await click('Archivar cuenta')
    expect(text()).toContain('¿Archivar «Efectivo»?')
    expect(text()).toContain('Su saldo de L 123.45 seguirá contando en tu total.')
    await click('Volver')
    expect(mocks.setAccountArchived).not.toHaveBeenCalled()
    await openMenu('Efectivo')
    await click('Archivar cuenta')
    // El servidor ya la tiene archivada cuando la pantalla se actualiza en segundo plano.
    mocks.listAccounts.mockResolvedValue([{ ...cash, archived_at: '2026-10-09T12:00:00Z' }])
    await click('Archivar', body().querySelector('[role="alertdialog"]') as HTMLElement)
    expect(mocks.setAccountArchived).toHaveBeenCalledWith('ws', 'cash', true, expect.anything())
    expect(body().querySelector('.detail-archived')!.textContent).toContain('Archivada')
    expect(body().querySelector('[aria-label="Acciones de Efectivo"]')).toBeNull()
    mocks.listAccounts.mockResolvedValue([cash])
    await click('Deshacer')
    expect(mocks.setAccountArchived).toHaveBeenLastCalledWith(
      'ws',
      'cash',
      false,
      expect.anything(),
    )
    expect(text()).toContain('Cuenta restaurada.')
    expect(body().querySelector('.detail-archived')).toBeNull()
  })

  it('opens the archived ones when there are no others, and restores from the account', async () => {
    mocks.listAccounts.mockResolvedValue([{ ...cash, archived_at: '2026-10-09T12:00:00Z' }])
    mocks.setAccountArchived.mockResolvedValue(cash)
    await mountView()
    expect(text()).toContain('Todas tus cuentas están archivadas.')
    expect(folded()).toBe(false)
    rows()[0]!.click()
    await flushPromises()
    await click('Restaurar cuenta')
    expect(mocks.setAccountArchived).toHaveBeenCalledWith('ws', 'cash', false, expect.anything())
  })

  it('classifies the accounts without a kind, retries what failed and remembers the rest', async () => {
    const bank = { ...cash, id: 'a', name: 'Banco Uno', kind: 'other' as const }
    const odd = { ...cash, id: 'b', name: 'Zeta', kind: 'other' as const }
    mocks.listAccounts.mockResolvedValue([bank, odd])
    await mountView()
    await click(/2 cuentas sin tipo/)
    // El banco ya viene propuesto por su nombre.
    expect(field('input[name="kind-a"][value="bank"]').checked).toBe(true)
    expect(field('input[name="kind-b"][value="other"]').checked).toBe(true)
    mocks.updateAccount.mockRejectedValueOnce(new Error('Sin conexión'))
    await click('Aplicar 1 cambio')
    expect(alert()).toContain('No pudimos guardarlo')
    mocks.updateAccount.mockResolvedValue({ ...bank, kind: 'bank' })
    await click('Aplicar 1 cambio')
    // Solo cambia el tipo: ni el saldo, ni el color, ni si suma.
    expect(mocks.updateAccount).toHaveBeenLastCalledWith(
      'ws',
      'a',
      { name: 'Banco Uno', kind: 'bank', includeInTotal: true },
      expect.anything(),
    )
    expect(body().querySelector('.sheet')).toBeNull()
    expect(body().querySelector('.hint-banner')).toBeNull()
    expect(localStorage.getItem('pisto.otherAccounts.ws')).toBe('["b"]')
  })

  it('does not show write controls to viewers', async () => {
    mocks.listAccounts.mockResolvedValue([{ ...cash, kind: 'other' }])
    await mountView({ ...owner, role: 'viewer' })
    expect(text()).toContain('Personal · Solo lectura')
    expect(text()).not.toContain('Nueva cuenta')
    expect(body().querySelector('.hint-banner')).toBeNull()
    rows()[0]!.click()
    await flushPromises()
    expect(body().querySelector('[aria-label="Acciones de Efectivo"]')).toBeNull()
    expect(body().querySelector('.detail-actions')!.textContent).toMatch(
      /^\s*Análisis\s*Movimientos\s*$/,
    )
  })

  it('reports a failure to load, with a retry, and refreshes quietly after a change', async () => {
    mocks.listAccounts.mockRejectedValueOnce(new Error('Tu sesión no es válida.'))
    await mountView()
    expect(body().querySelector('[role="alert"]')!.textContent).toContain('Tu sesión no es válida.')
    await click('Reintentar')
    expect(rows()).toHaveLength(1)
    mocks.listAccounts.mockRejectedValueOnce(new Error('Sin conexión'))
    useUiStore().notifyChanged()
    await flushPromises()
    expect(rows()).toHaveLength(1)
    expect(body().querySelector('[role="alert"]')).toBeNull()
  })
})
