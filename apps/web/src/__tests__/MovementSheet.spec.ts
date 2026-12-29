import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { ApiError } from '../lib/api'
import type { Account } from '../lib/accounts'
import type { Category, NewCategory } from '../lib/categories'
import type { Movement, MovementChanges, MovementFilters, MovementPage } from '../lib/transactions'
import MovementSheet from '../components/MovementSheet.vue'
import { useConfirmStore } from '../stores/confirm'
import { useToastStore } from '../stores/toasts'
import { useUiStore } from '../stores/ui'

const mocks = vi.hoisted(() => ({
  listAccounts: vi.fn<(ws: string) => Promise<Account[]>>(),
  listCategories: vi.fn<(ws: string) => Promise<Category[]>>(),
  listMovements: vi.fn<(ws: string, filters: MovementFilters) => Promise<MovementPage>>(),
  createMovement:
    vi.fn<(ws: string, data: MovementChanges & { operationId: string }) => Promise<Movement>>(),
  updateMovement: vi.fn<(ws: string, id: string, data: MovementChanges) => Promise<Movement>>(),
  cancelMovement: vi.fn<(ws: string, id: string) => Promise<Movement>>(),
  getNoteSuggestions: vi.fn<(ws: string, query: { kind: string }) => Promise<string[]>>(),
  createCategory: vi.fn<(ws: string, data: NewCategory) => Promise<Category>>(),
}))
vi.mock('../lib/accounts', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/accounts')>()),
  listAccounts: mocks.listAccounts,
}))
vi.mock('../lib/categories', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/categories')>()),
  listCategories: mocks.listCategories,
  createCategory: mocks.createCategory,
}))
vi.mock('../lib/transactions', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/transactions')>()),
  ...mocks,
}))

const workspace = { id: 'ws', base_currency: 'HNL', role: 'owner' }
const account = (id: string, currency = 'HNL', archived = false): Account => ({
  id,
  workspace_id: 'ws',
  name: id,
  kind: 'cash',
  currency,
  include_in_total: true,
  balance_minor: '0',
  archived_at: archived ? '2026-01-01' : null,
})
const category = (id: string, name: string, kind: 'income' | 'expense' = 'expense'): Category => ({
  id,
  workspace_id: 'ws',
  name,
  kind,
  color: null,
  icon: null,
})
const saved = (changes: Partial<Movement> = {}): Movement => ({
  id: 'new',
  kind: 'expense',
  category_id: 'food',
  category_name: 'Comida',
  occurred_at: new Date().toISOString(),
  note: '',
  deleted_at: null,
  entries: [{ account_id: 'cash', account_name: 'cash', currency: 'HNL', amount_minor: '-100' }],
  ...changes,
})

let wrapper: VueWrapper | undefined
const body = () => document.body
const q = <T extends HTMLElement>(selector: string) => body().querySelector<T>(selector)!
const buttons = () => [...body().querySelectorAll<HTMLButtonElement>('button')]
const button = (label: string | RegExp) =>
  buttons().find((b) =>
    typeof label === 'string' ? b.textContent?.trim() === label : label.test(b.textContent ?? ''),
  )!
async function type(value: string) {
  const input = q<HTMLInputElement>('#movement-amount')
  input.value = value
  input.dispatchEvent(new Event('input', { bubbles: true }))
  await flushPromises()
  return input
}
async function choose(name: string) {
  q(`.tile[title="${name}"]`).click()
  await flushPromises()
}
async function click(label: string | RegExp) {
  button(label).click()
  await flushPromises()
}
const save = async () => {
  q('.entry-foot [type="submit"]').click()
  await flushPromises()
}
const saveText = () => q('.entry-foot [type="submit"]').textContent?.trim()
const radios = (group: string) => [
  ...body().querySelectorAll<HTMLInputElement>(`input[name="${group}"]`),
]
const chosen = (group: string) => radios(group).find((r) => r.checked)?.value
async function pickRadio(group: string, value: string) {
  radios(group)
    .find((r) => r.value === value)!
    .click()
  await flushPromises()
}
async function writeNote(value: string) {
  const input = q<HTMLInputElement>('#movement-note')
  input.value = value
  input.dispatchEvent(new Event('input', { bubbles: true }))
  await flushPromises()
}
const close = async () => {
  q('[aria-label="Cerrar"]').click()
  await flushPromises()
}
async function open(
  movement: Movement | null = null,
  start = (ui: ReturnType<typeof useUiStore>) => ui.openMovementSheet(movement),
) {
  const ui = useUiStore()
  wrapper = mount(MovementSheet, {
    attachTo: document.body,
    props: { workspace },
    global: { stubs: { RouterLink: { template: '<a><slot /></a>' } } },
  })
  start(ui)
  await flushPromises()
  await flushPromises()
  return ui
}

beforeEach(() => {
  setActivePinia(createPinia())
  vi.clearAllMocks()
  localStorage.clear()
  mocks.listAccounts.mockResolvedValue([account('cash'), account('bank'), account('usd', 'USD')])
  mocks.listCategories.mockResolvedValue([
    category('food', 'Comida'),
    category('home', 'Hogar'),
    category('pay', 'Salario', 'income'),
  ])
  mocks.listMovements.mockResolvedValue({ items: [], total: 0, limit: 100, offset: 0, summary: [] })
  mocks.createMovement.mockResolvedValue(saved())
  mocks.updateMovement.mockResolvedValue(saved())
  mocks.cancelMovement.mockResolvedValue(saved())
  mocks.getNoteSuggestions.mockResolvedValue([])
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
})

describe('Nuevo movimiento', () => {
  it('opens ready to type, and the button says what is missing', async () => {
    await open()
    expect(q('.visually-hidden').textContent).toBe('Nuevo movimiento')
    expect(document.activeElement?.id).toBe('movement-amount')
    expect(saveText()).toBe('Escribe el importe')
    expect(q<HTMLButtonElement>('.entry-foot [type="submit"]').disabled).toBe(true)
    const tiles = [...body().querySelectorAll('.tile-name')].map((n) => n.textContent)
    expect(tiles).toEqual(['Comida', 'Hogar', 'Nueva'])
    await type('5')
    expect(saveText()).toBe('Elige una categoría')
    await choose('Comida')
    expect(saveText()).toBe('Guardar gasto')
  })

  it('saves an expense with exactly the typed amount, the account and the category', async () => {
    const ui = await open()
    await type('125.5')
    await choose('Hogar')
    await save()
    const [ws, data] = mocks.createMovement.mock.calls[0]!
    expect(ws).toBe('ws')
    expect(data).toMatchObject({
      kind: 'expense',
      accountId: 'cash',
      categoryId: 'home',
      amountMinor: '12550',
      note: '',
    })
    expect(data.operationId).toMatch(/^[0-9a-f-]{36}$/)
    expect(Date.parse(data.occurredAt)).not.toBeNaN()
    expect(ui.sheetOpen).toBe(false)
    expect(ui.dataVersion).toBe(1)
    expect(localStorage.getItem('pisto.lastAccount.ws')).toBe('cash')
  })

  it('says what was saved, and can undo it', async () => {
    const ui = await open()
    await type('1250')
    await choose('Comida')
    await save()
    const toasts = useToastStore()
    expect(toasts.toasts[0]!.message).toBe('Gasto de L 1,250.00 en cash')
    expect(toasts.toasts[0]!.actionLabel).toBe('Deshacer')
    toasts.toasts[0]!.onAction!()
    await flushPromises()
    expect(mocks.cancelMovement).toHaveBeenCalledWith('ws', 'new')
    expect(toasts.toasts.some((t) => t.message === 'Movimiento anulado.')).toBe(true)
    expect(ui.dataVersion).toBe(2)
  })

  it('shows the amount grouped, with the symbol of the account', async () => {
    await open()
    expect((await type('1250.5')).value).toBe('1,250.5')
    expect(q('.amount-symbol').textContent).toBe('L')
    await pickRadio('movement-account', 'usd')
    expect(q('.amount-symbol').textContent).toBe('$')
  })

  it('does not accept zero', async () => {
    await open()
    await choose('Comida')
    await type('0')
    expect(saveText()).toBe('Escribe el importe')
  })

  it('says how the account will be left, without forbidding it', async () => {
    mocks.listAccounts.mockResolvedValue([
      { ...account('cash'), balance_minor: '10000' },
      { ...account('visa'), kind: 'credit', balance_minor: '-5000' },
    ])
    await open()
    expect(body().querySelector('.mini-preview')).toBeNull()
    await type('30')
    expect(q('.mini-preview').textContent).toBe('Quedan L 70.00')
    await type('130')
    expect(q('.mini-preview').textContent).toBe('Faltan L 30.00')
    await choose('Comida')
    expect(saveText()).toBe('Guardar gasto')
    await pickRadio('movement-account', 'visa')
    expect(q('.mini-preview').textContent).toBe('Deberás L 180.00')
    await pickRadio('kind', 'income')
    await pickRadio('movement-account', 'cash')
    expect(q('.mini-preview').textContent).toBe('Tendrá L 230.00')
  })

  it('makes a transfer only after choosing where it goes, in the same currency', async () => {
    mocks.listAccounts.mockResolvedValue([
      account('cash'),
      account('bank'),
      account('save'),
      account('usd', 'USD'),
    ])
    await open()
    await pickRadio('kind', 'transfer')
    await type('20')
    expect(body().querySelector('.tile')).toBeNull()
    expect(radios('movement-destination').map((r) => r.value)).toEqual(['bank', 'save'])
    expect(chosen('movement-destination')).toBeUndefined()
    expect(saveText()).toBe('Elige la cuenta de destino')
    await pickRadio('movement-destination', 'save')
    await save()
    const data = mocks.createMovement.mock.calls[0]![1]
    expect(data).toMatchObject({
      kind: 'transfer',
      accountId: 'cash',
      destinationAccountId: 'save',
      amountMinor: '2000',
    })
    expect(data.categoryId).toBeUndefined()
    expect(useToastStore().toasts[0]!.message).toBe('Transferencia de L 20.00 a save')
  })

  it('proposes the destination when there is only one, and says when there is none', async () => {
    await open()
    await pickRadio('kind', 'transfer')
    expect(chosen('movement-destination')).toBe('bank')
    await type('5')
    await pickRadio('movement-account', 'usd')
    expect(body().textContent).toContain('Necesitas otra cuenta activa en USD')
    expect(saveText()).toBe('Falta otra cuenta')
  })

  it('starts from a shortcut with its accounts already chosen', async () => {
    await open(null, (ui) =>
      ui.startMovement({ kind: 'transfer', accountId: 'bank', destinationId: 'cash' }),
    )
    expect(chosen('kind')).toBe('transfer')
    expect(chosen('movement-account')).toBe('bank')
    expect(chosen('movement-destination')).toBe('cash')
  })

  it('keeps the category of each kind while switching', async () => {
    await open()
    await choose('Hogar')
    await pickRadio('kind', 'income')
    expect(body().querySelector('.tile.is-selected')).toBeNull()
    await choose('Salario')
    await pickRadio('kind', 'expense')
    expect(q('.tile.is-selected').title).toBe('Hogar')
  })

  it('suggests the category from the note, never over one the person chose', async () => {
    await open()
    await writeNote('almuerzo')
    expect(q('.tile.is-selected').textContent).toContain('sugerida')
    expect(q('.tile.is-selected').title).toBe('Comida')
    await writeNote('')
    expect(body().querySelector('.tile.is-selected')).toBeNull()
    await choose('Hogar')
    await writeNote('almuerzo')
    expect(q('.tile.is-selected').title).toBe('Hogar')
    expect(q('.tile.is-selected').textContent).not.toContain('sugerida')
  })

  it('proposes the account usually used with the category, unless one was chosen', async () => {
    const used = (id: string) =>
      saved({
        id,
        category_id: 'home',
        entries: [
          { account_id: 'bank', account_name: 'bank', currency: 'HNL', amount_minor: '-1' },
        ],
      })
    mocks.listMovements.mockResolvedValue({
      items: [used('1'), used('2')],
      total: 2,
      limit: 100,
      offset: 0,
      summary: [],
    })
    await open()
    expect(chosen('movement-account')).toBe('cash')
    await choose('Hogar')
    expect(chosen('movement-account')).toBe('bank')
    await choose('Comida')
    expect(chosen('movement-account')).toBe('cash')
    await pickRadio('movement-account', 'cash')
    await choose('Hogar')
    expect(chosen('movement-account')).toBe('cash')
  })

  it('offers the notes already used in the category, and puts one with a tap', async () => {
    mocks.getNoteSuggestions.mockResolvedValue(['Netflix', 'Luz'])
    await open()
    await choose('Hogar')
    expect(mocks.getNoteSuggestions.mock.calls[0]![1]).toMatchObject({
      kind: 'expense',
      categoryId: 'home',
    })
    await click('Luz')
    expect(q<HTMLInputElement>('#movement-note').value).toBe('Luz')
    await click('Luz')
    expect(q<HTMLInputElement>('#movement-note').value).toBe('')
  })

  it('shows nine categories and opens the rest with a search', async () => {
    mocks.listCategories.mockResolvedValue(
      Array.from({ length: 12 }, (_, i) => category(`c${i}`, `Cosa ${String(i).padStart(2, '0')}`)),
    )
    await open()
    expect(body().querySelectorAll('.tile')).toHaveLength(10)
    q('[aria-label="Ver todas las categorías (12)"]').click()
    await flushPromises()
    const search = q<HTMLInputElement>('#category-search')
    search.value = '11'
    search.dispatchEvent(new Event('input'))
    await flushPromises()
    await choose('Cosa 11')
    // Ya elegida, ocupa el último sitio; las demás siguen donde estaban.
    const names = [...body().querySelectorAll('.tile-name')].map((n) => n.textContent)
    expect(names).toHaveLength(10)
    expect([names[0], names[8]]).toEqual(['Cosa 00', 'Cosa 11'])
  })

  it('creates a category without losing what was written', async () => {
    mocks.createCategory.mockImplementation(async (_ws, data) => category('new', data.name))
    const ui = await open()
    await type('90')
    q('[aria-label="Nueva categoría"]').click()
    await vi.waitFor(() => expect(q('#category-name')).not.toBeNull())
    const name = q<HTMLInputElement>('#category-name')
    name.value = 'Veterinario'
    name.dispatchEvent(new Event('input'))
    await flushPromises()
    q('.sheet.is-stacked [type="submit"]').click()
    await flushPromises()
    expect(mocks.createCategory.mock.calls[0]![1]).toMatchObject({
      name: 'Veterinario',
      kind: 'expense',
    })
    expect(mocks.createMovement).not.toHaveBeenCalled()
    expect(ui.sheetOpen).toBe(true)
    expect(q<HTMLInputElement>('#movement-amount').value).toBe('90')
    expect(q('.tile.is-selected').title).toBe('Veterinario')
  })

  it('keeps the sheet open to add another, with a new operation each time', async () => {
    const ui = await open()
    await type('5')
    await choose('Comida')
    q('[aria-label="Guardar y añadir otro"]').click()
    await flushPromises()
    expect(ui.sheetOpen).toBe(true)
    expect(q<HTMLInputElement>('#movement-amount').value).toBe('')
    expect(q('.entry-saved').textContent).toMatch(/Guardado ·\s+Gasto de L 5\.00 en cash/)
    await type('7')
    await choose('Comida')
    await save()
    const [first, second] = mocks.createMovement.mock.calls.map(([, data]) => data.operationId)
    expect(first).not.toBe(second)
    expect(ui.sheetOpen).toBe(false)
    expect(useToastStore().toasts[0]!.message).toBe('2 movimientos guardados')
  })

  it('asks before closing with something written, and closes at once when there is nothing', async () => {
    const ui = await open()
    await type('450')
    q('.movement-sheet').dispatchEvent(
      new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }),
    )
    await flushPromises()
    const confirm = useConfirmStore()
    expect(confirm.state?.title).toBe('¿Salir sin guardar?')
    confirm.answer(false)
    await flushPromises()
    expect(ui.sheetOpen).toBe(true)
    expect(q<HTMLInputElement>('#movement-amount').value).toBe('450')
    await close()
    confirm.answer(true)
    await flushPromises()
    expect(ui.sheetOpen).toBe(false)
    ui.openMovementSheet()
    await flushPromises()
    await flushPromises()
    await close()
    expect(confirm.state).toBeNull()
    expect(ui.sheetOpen).toBe(false)
  })

  it('goes to «Anotar varios» from the header', async () => {
    const ui = await open()
    q('[aria-label="Anotar varios"]').click()
    await flushPromises()
    expect([ui.sheetOpen, ui.batchOpen]).toEqual([false, true])
  })

  it('after a doubtful answer, locks the data and retries exactly the same request', async () => {
    mocks.createMovement.mockRejectedValueOnce(new TypeError('Failed to fetch'))
    const ui = await open()
    await type('5')
    await choose('Comida')
    await save()
    expect(body().textContent).toContain('No sabemos si llegó a guardarse')
    expect(q<HTMLInputElement>('#movement-amount').disabled).toBe(true)
    expect(ui.sheetOpen).toBe(true)
    await close()
    expect(useConfirmStore().state?.title).toBe('¿Salir sin confirmar?')
    useConfirmStore().answer(false)
    await flushPromises()
    await click('Reintentar')
    const [a, b] = mocks.createMovement.mock.calls
    expect(b![1]).toEqual(a![1])
    expect(ui.sheetOpen).toBe(false)
  })

  it('after a definitive rejection (4xx) lets the person fix it, keeping the operation', async () => {
    mocks.createMovement.mockRejectedValueOnce(
      new ApiError('Revisa los datos ingresados y el formato de los campos.', 400),
    )
    await open()
    await type('5')
    await choose('Comida')
    await save()
    expect(body().textContent).toContain('Revisa los datos ingresados')
    expect(q<HTMLInputElement>('#movement-amount').disabled).toBe(false)
    await type('6')
    await save()
    const [a, b] = mocks.createMovement.mock.calls
    expect(b![1].operationId).toBe(a![1].operationId)
    expect(b![1].amountMinor).toBe('600')
  })

  it('treats a conflict (409) as doubtful, not as something to fix', async () => {
    mocks.createMovement.mockRejectedValueOnce(
      new ApiError('Este intento ya se guardó con otros datos.', 409),
    )
    await open()
    await type('5')
    await choose('Comida')
    await save()
    expect(q<HTMLInputElement>('#movement-amount').disabled).toBe(true)
  })

  it('remembers the last account used in this browser', async () => {
    localStorage.setItem('pisto.lastAccount.ws', 'bank')
    await open()
    expect(chosen('movement-account')).toBe('bank')
  })

  it('says so when the accounts cannot be loaded, and retries', async () => {
    mocks.listAccounts.mockRejectedValueOnce(new Error('x'))
    await open()
    expect(body().textContent).toContain('No pudimos cargar tus cuentas y categorías.')
    await click('Reintentar')
    expect(body().querySelectorAll('.tile').length).toBeGreaterThan(1)
  })
})

describe('Repetir movimiento', () => {
  it('starts with the data of the other, dated today, as a new one', async () => {
    const past = saved({
      id: 'old',
      note: 'Almuerzo',
      occurred_at: new Date(2026, 1, 3).toISOString(),
      entries: [
        { account_id: 'bank', account_name: 'bank', currency: 'HNL', amount_minor: '-1250' },
      ],
    })
    const ui = await open(null, (store) => store.repeatMovement(past))
    expect(body().textContent).toContain('Repetir movimiento')
    expect(q<HTMLInputElement>('#movement-amount').value).toBe('12.50')
    expect(chosen('movement-account')).toBe('bank')
    await save()
    const data = mocks.createMovement.mock.calls[0]![1]
    expect(data).toMatchObject({ amountMinor: '1250', note: 'Almuerzo', categoryId: 'food' })
    expect(Date.now() - Date.parse(data.occurredAt)).toBeLessThan(60_000)
    expect(mocks.updateMovement).not.toHaveBeenCalled()
    expect(ui.sheetOpen).toBe(false)
  })
})

describe('Corregir movimiento', () => {
  const original = saved({
    id: 'm1',
    note: 'Almuerzo',
    occurred_at: new Date(2026, 8, 3, 8, 15, 20).toISOString(),
    entries: [{ account_id: 'bank', account_name: 'bank', currency: 'HNL', amount_minor: '-1250' }],
  })

  it('opens filled in, with the type fixed', async () => {
    await open(original)
    expect(q('.sheet-title').textContent).toBe('Corregir gasto')
    expect(radios('kind')).toHaveLength(0)
    expect(q<HTMLInputElement>('#movement-amount').value).toBe('12.50')
    expect(chosen('movement-account')).toBe('bank')
    expect(q<HTMLInputElement>('#movement-note').value).toBe('Almuerzo')
    expect(q<HTMLInputElement>('input[type="date"]').value).toBe('2026-09-03')
    expect(saveText()).toBe('Guardar cambios')
    expect(body().querySelector('[aria-label="Guardar y añadir otro"]')).toBeNull()
  })

  it('does not count its old amount twice in how the account will be left', async () => {
    mocks.listAccounts.mockResolvedValue([{ ...account('bank'), balance_minor: '8750' }])
    await open(original)
    expect(q('.mini-preview').textContent).toBe('Quedan L 87.50')
    await type('20')
    expect(q('.mini-preview').textContent).toBe('Quedan L 80.00')
  })

  it('only asks before closing if something was changed', async () => {
    const ui = await open(saved({ note: 'Almuerzo' }))
    await choose('Hogar')
    await close()
    const confirm = useConfirmStore()
    expect(confirm.state?.message).toBe('Se perderán los cambios que hiciste.')
    confirm.answer(false)
    await choose('Comida')
    await close()
    expect(confirm.state).toBeNull()
    expect(ui.sheetOpen).toBe(false)
  })

  it('saves with PATCH, without operation, keeping the original time', async () => {
    const ui = await open(original)
    await type('15')
    await save()
    expect(mocks.createMovement).not.toHaveBeenCalled()
    const [ws, id, data] = mocks.updateMovement.mock.calls[0]!
    expect([ws, id]).toEqual(['ws', 'm1'])
    expect(data.amountMinor).toBe('1500')
    expect(data.accountId).toBe('bank')
    expect('operationId' in data).toBe(false)
    const when = new Date(data.occurredAt)
    expect([when.getHours(), when.getMinutes(), when.getSeconds()]).toEqual([8, 15, 20])
    expect(useToastStore().toasts[0]!.message).toBe('Movimiento corregido.')
    expect(ui.sheetOpen).toBe(false)
  })

  it('asks for another account when the original one is archived', async () => {
    mocks.listAccounts.mockResolvedValue([account('cash'), account('bank', 'HNL', true)])
    await open(original)
    expect(body().textContent).toContain('ya no está activa')
    expect(saveText()).toBe('Elige una cuenta')
    await pickRadio('movement-account', 'cash')
    expect(body().textContent).not.toContain('ya no está activa')
    expect(saveText()).toBe('Guardar cambios')
  })

  it('reads an income from its positive entry', async () => {
    await open(
      saved({
        id: 'i1',
        kind: 'income',
        category_id: 'pay',
        entries: [
          { account_id: 'cash', account_name: 'cash', currency: 'HNL', amount_minor: '50000' },
        ],
      }),
    )
    expect(q('.sheet-title').textContent).toBe('Corregir ingreso')
    expect(q<HTMLInputElement>('#movement-amount').value).toBe('500')
    expect(saveText()).toBe('Guardar cambios')
  })
})
