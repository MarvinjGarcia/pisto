import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { ApiError } from '../lib/api'
import type { Account } from '../lib/accounts'
import type { Category } from '../lib/categories'
import type { Movement, MovementChanges, MovementFilters, MovementPage } from '../lib/transactions'
import MovementSheet from '../components/MovementSheet.vue'
import { useToastStore } from '../stores/toasts'
import { useUiStore } from '../stores/ui'

const mocks = vi.hoisted(() => ({
  listAccounts: vi.fn<(ws: string) => Promise<Account[]>>(),
  listCategories: vi.fn<(ws: string) => Promise<Category[]>>(),
  listMovements: vi.fn<(ws: string, filters: MovementFilters) => Promise<MovementPage>>(),
  createMovement:
    vi.fn<(ws: string, data: MovementChanges & { operationId: string }) => Promise<Movement>>(),
  updateMovement: vi.fn<(ws: string, id: string, data: MovementChanges) => Promise<Movement>>(),
}))
vi.mock('../lib/accounts', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/accounts')>()),
  listAccounts: mocks.listAccounts,
}))
vi.mock('../lib/categories', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/categories')>()),
  listCategories: mocks.listCategories,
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
  button(name).click()
  await flushPromises()
}
async function open(movement: Movement | null = null) {
  const ui = useUiStore()
  wrapper = mount(MovementSheet, { attachTo: document.body, props: { workspace } })
  ui.openMovementSheet(movement)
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
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
})

describe('Nuevo movimiento', () => {
  it('opens ready to type, asks for the history only to order the categories', async () => {
    await open()
    expect(q('.sheet-title').textContent).toBe('Nuevo movimiento')
    expect(mocks.listMovements).toHaveBeenCalledWith(
      'ws',
      { offset: 0, limit: 100 },
      expect.anything(),
    )
    expect(button('Guardar').disabled).toBe(true)
    expect(body().textContent).toContain('Comida')
    expect(body().textContent).not.toContain('Salario')
  })

  it('saves an expense with exactly the typed amount, the account and the category', async () => {
    const ui = await open()
    await type('125.5')
    await choose('Hogar')
    expect(button('Guardar').disabled).toBe(false)
    button('Guardar').click()
    await flushPromises()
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
    expect(useToastStore().toasts[0]!.message).toBe('Movimiento registrado.')
    expect(localStorage.getItem('pisto.lastAccount.ws')).toBe('cash')
  })

  it('cleans what is typed: digits and one decimal separator, two decimals, nine digits', async () => {
    await open()
    expect((await type('12a3,456')).value).toBe('123.45')
    expect((await type('1234567890123')).value).toBe('123456789')
    expect((await type('.5')).value).toBe('0.5')
    expect((await type('007')).value).toBe('7')
    expect((await type('1.2.3')).value).toBe('1.23')
  })

  it('shows the amount with thousands separators and the currency of the account', async () => {
    await open()
    await type('1250.5')
    expect(q('.amount-echo').textContent).toContain('HNL 1,250.5')
    expect(q('.amount-symbol').textContent).toBe('L')
  })

  it('does not accept zero or a missing category', async () => {
    await open()
    await type('0')
    await choose('Comida')
    expect(button('Guardar').disabled).toBe(true)
    await type('5')
    expect(button('Guardar').disabled).toBe(false)
  })

  it('makes a transfer between two active accounts of the same currency', async () => {
    await open()
    ;(q('input[type="radio"][value="transfer"]') as HTMLInputElement).click()
    await flushPromises()
    expect(body().textContent).not.toContain('Más usadas')
    const options = [...body().querySelectorAll('select')].map((s) =>
      [...s.options].map((o) => o.textContent?.trim()),
    )
    expect(options[1]).toEqual(['bank · HNL'])
    await type('20')
    button('Guardar').click()
    await flushPromises()
    const data = mocks.createMovement.mock.calls[0]![1]
    expect(data).toMatchObject({
      kind: 'transfer',
      accountId: 'cash',
      destinationAccountId: 'bank',
      amountMinor: '2000',
    })
    expect(data.categoryId).toBeUndefined()
  })

  it('keeps the sheet open to add another, with a new operation each time', async () => {
    const ui = await open()
    await type('5')
    await choose('Comida')
    button('Guardar y añadir otro').click()
    await flushPromises()
    expect(ui.sheetOpen).toBe(true)
    expect(q<HTMLInputElement>('#movement-amount').value).toBe('')
    expect(body().textContent).toContain('Guardado. Puedes añadir otro.')
    await type('7')
    await choose('Comida')
    button('Guardar').click()
    await flushPromises()
    const [first, second] = mocks.createMovement.mock.calls.map(([, data]) => data.operationId)
    expect(first).not.toBe(second)
    expect(ui.sheetOpen).toBe(false)
  })

  it('after a doubtful answer, locks the data and retries exactly the same request', async () => {
    mocks.createMovement.mockRejectedValueOnce(new TypeError('Failed to fetch'))
    const ui = await open()
    await type('5')
    await choose('Comida')
    button('Guardar').click()
    await flushPromises()
    expect(body().textContent).toContain('No pudimos guardar el movimiento')
    expect(body().textContent).toContain('La respuesta no fue concluyente')
    expect(q<HTMLInputElement>('#movement-amount').disabled).toBe(true)
    expect(ui.sheetOpen).toBe(true)
    button('Reintentar').click()
    await flushPromises()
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
    button('Guardar').click()
    await flushPromises()
    expect(body().textContent).toContain('Revisa los datos ingresados')
    expect(q<HTMLInputElement>('#movement-amount').disabled).toBe(false)
    await type('6')
    button('Guardar').click()
    await flushPromises()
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
    button('Guardar').click()
    await flushPromises()
    expect(q<HTMLInputElement>('#movement-amount').disabled).toBe(true)
  })

  it('remembers the last account used in this browser', async () => {
    localStorage.setItem('pisto.lastAccount.ws', 'bank')
    await open()
    expect(q<HTMLSelectElement>('.sheet select').value).toBe('bank')
  })

  it('says so when the accounts cannot be loaded, and retries', async () => {
    mocks.listAccounts.mockRejectedValueOnce(new Error('x'))
    await open()
    expect(body().textContent).toContain('No pudimos cargar tus cuentas y categorías.')
    button('Reintentar').click()
    await flushPromises()
    expect(body().textContent).toContain('Más usadas')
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
    expect(q('.sheet-title').textContent).toBe('Corregir movimiento')
    expect(q('.chip-fixed').textContent).toBe('Gasto')
    expect(q<HTMLInputElement>('#movement-amount').value).toBe('12.50')
    expect(q<HTMLSelectElement>('.sheet select').value).toBe('bank')
    expect(q<HTMLTextAreaElement>('textarea').value).toBe('Almuerzo')
    expect(button('Guardar cambios').disabled).toBe(false)
    expect(buttons().some((b) => b.textContent?.includes('añadir otro'))).toBe(false)
  })

  it('saves with PATCH, without operation, keeping the original time', async () => {
    const ui = await open(original)
    await type('15')
    button('Guardar cambios').click()
    await flushPromises()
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
    expect(button('Guardar cambios').disabled).toBe(true)
    const select = q<HTMLSelectElement>('.sheet select')
    select.value = 'cash'
    select.dispatchEvent(new Event('change'))
    await flushPromises()
    expect(body().textContent).not.toContain('ya no está activa')
    expect(button('Guardar cambios').disabled).toBe(false)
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
    expect(q('.chip-fixed').textContent).toBe('Ingreso')
    expect(q<HTMLInputElement>('#movement-amount').value).toBe('500')
    expect(button('Guardar cambios').disabled).toBe(false)
  })
})
