import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import type { Account } from '../lib/accounts'
import type { Category } from '../lib/categories'
import type { Movement, MovementChanges, MovementPage } from '../lib/transactions'
import BatchSheet from '../components/movements/BatchSheet.vue'
import { useConfirmStore } from '../stores/confirm'
import { useToastStore } from '../stores/toasts'
import { useUiStore } from '../stores/ui'

type Created = MovementChanges & { operationId: string }
const mocks = vi.hoisted(() => ({
  listAccounts: vi.fn<() => Promise<Account[]>>(),
  listCategories: vi.fn<() => Promise<Category[]>>(),
  listMovements: vi.fn<() => Promise<MovementPage>>(),
  createMovement: vi.fn<(ws: string, data: Created) => Promise<Movement>>(),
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
  listMovements: mocks.listMovements,
  createMovement: mocks.createMovement,
}))

const account = (id: string): Account => ({
  id,
  workspace_id: 'ws',
  name: id,
  kind: 'cash',
  currency: 'HNL',
  include_in_total: true,
  balance_minor: '0',
  archived_at: null,
})
const category = (id: string, name: string, kind: 'income' | 'expense' = 'expense'): Category => ({
  id,
  workspace_id: 'ws',
  name,
  kind,
  color: null,
  icon: null,
})

let wrapper: VueWrapper | undefined
const q = <T extends HTMLElement>(selector: string) => document.body.querySelector<T>(selector)!
const rows = () => [...document.body.querySelectorAll<HTMLElement>('.batch-list .movement-row')]
const action = () => q<HTMLButtonElement>('.entry-foot [type="submit"]')
const press = async (element: HTMLElement) => {
  element.click()
  await flushPromises()
}
const button = (label: string) =>
  [...document.body.querySelectorAll<HTMLElement>('button')].find(
    (b) => b.textContent?.trim() === label,
  )!
async function write(text: string) {
  const area = q<HTMLTextAreaElement>('.batch-text')
  area.value = text
  area.dispatchEvent(new Event('input'))
  await flushPromises()
}
async function open() {
  const ui = useUiStore()
  ui.batchOpen = true
  wrapper = mount(BatchSheet, {
    attachTo: document.body,
    props: { workspace: { id: 'ws', base_currency: 'HNL' } },
  })
  await flushPromises()
  await flushPromises()
  return ui
}
const sent = () => mocks.createMovement.mock.calls.map(([, data]) => data)

beforeEach(() => {
  vi.useFakeTimers({ toFake: ['Date'], now: new Date(2026, 11, 13, 18, 30) })
  // Sin la pausa del final: la hoja se cierra al guardar el último.
  vi.stubGlobal('matchMedia', () => ({ matches: true, addEventListener: () => {} }))
  setActivePinia(createPinia())
  vi.clearAllMocks()
  localStorage.clear()
  mocks.listAccounts.mockResolvedValue([account('cash'), account('bank')])
  mocks.listCategories.mockResolvedValue([
    category('food', 'Comida'),
    category('fuel', 'Gasolina'),
    category('pay', 'Salario', 'income'),
  ])
  mocks.listMovements.mockResolvedValue({ items: [], total: 0, limit: 100, offset: 0, summary: [] })
  mocks.createMovement.mockResolvedValue({} as Movement)
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
  vi.unstubAllGlobals()
  vi.useRealTimers()
})

describe('Anotar varios', () => {
  it('understands the list, suggests the categories and saves them one by one', async () => {
    const ui = await open()
    expect(document.body.textContent).toContain('con «+» es un ingreso')
    expect(action().disabled).toBe(true)
    await write('150 almuerzo\n800 gasolina ayer\n+12000 sueldo')
    expect(document.body.textContent).toContain('Entendí 3 movimientos')
    expect(action().textContent?.trim()).toBe('Revisar 3 movimientos')
    await press(action())
    expect(rows().map((r) => r.textContent)).toEqual([
      expect.stringMatching(/Almuerzo\s*Comida · sugerida.*−L 150\.00\s*Hoy/),
      expect.stringMatching(/Gasolina\s*Gasolina · sugerida.*−L 800\.00\s*Ayer/),
      expect.stringMatching(/Sueldo\s*Salario · sugerida.*\+L 12,000\.00\s*Hoy/),
    ])
    expect(q('.batch-total').textContent).toContain('+L 11,050.00')
    await press(action())
    expect(sent().map((d) => [d.kind, d.categoryId, d.amountMinor, d.note])).toEqual([
      ['expense', 'food', '15000', 'Almuerzo'],
      ['expense', 'fuel', '80000', 'Gasolina'],
      ['income', 'pay', '1200000', 'Sueldo'],
    ])
    expect(new Set(sent().map((d) => d.operationId)).size).toBe(3)
    // Quedan en la lista en el orden en que se escribieron, sin pasar de ahora.
    const [first, yesterday, last] = sent().map((d) => new Date(d.occurredAt))
    expect(first! < last!).toBe(true)
    expect(last!.getTime()).toBeLessThanOrEqual(Date.now())
    expect([yesterday!.getDate(), yesterday!.getHours()]).toEqual([12, 12])
    expect(ui.batchOpen).toBe(false)
    expect(ui.dataVersion).toBe(1)
    expect(useToastStore().toasts[0]!.message).toBe('3 movimientos guardados')
  })

  it('takes you to what has no category, and shares it with the same note', async () => {
    await open()
    await write('60 cosas\n70 cosas\n150 almuerzo')
    await press(action())
    expect(action().textContent?.trim()).toBe('Elegir 2 categorías')
    await press(action())
    expect(mocks.createMovement).not.toHaveBeenCalled()
    expect(rows()[0]!.getAttribute('aria-expanded')).toBe('true')
    await press(q('.batch-editor .tile[title="Gasolina"]'))
    expect(action().textContent?.trim()).toBe('Guardar 3 movimientos')
    await press(action())
    expect(sent().map((d) => d.categoryId)).toEqual(['fuel', 'fuel', 'food'])
  })

  it('says which lines have no amount', async () => {
    await open()
    await write('150 almuerzo\nregalo mamá')
    await press(action())
    expect(rows()).toHaveLength(1)
    expect(document.body.textContent).toContain('Esta línea no tiene importe y no se guardará:')
    expect(document.body.textContent).toContain('«regalo mamá»')
  })

  it('keeps what was saved when one fails, and retries only the rest with the same operation', async () => {
    mocks.createMovement
      .mockResolvedValueOnce({} as Movement)
      .mockRejectedValueOnce(new TypeError('Failed to fetch'))
    const ui = await open()
    await write('150 almuerzo\n800 gasolina')
    await press(action())
    await press(action())
    expect(document.body.textContent).toContain(
      'No pudimos guardar todos. Lo guardado se queda. Reintenta lo que falta.',
    )
    expect(action().textContent?.trim()).toBe('Reintentar (1)')
    expect(ui.batchOpen).toBe(true)
    await press(action())
    const operations = sent().map((d) => d.operationId)
    expect(operations).toHaveLength(3)
    expect(operations[2]).toBe(operations[1])
    expect(ui.batchOpen).toBe(false)
  })

  it('does not save twice what was saved after going back to the text', async () => {
    mocks.createMovement
      .mockResolvedValueOnce({} as Movement)
      .mockRejectedValueOnce(new TypeError('Failed to fetch'))
    await open()
    await write('150 almuerzo\n800 gasolina')
    await press(action())
    await press(action())
    await press(button('Volver a escribir'))
    expect(q<HTMLTextAreaElement>('.batch-text').value).toBe('800 gasolina')
    await press(action())
    await press(action())
    const operations = sent().map((d) => d.operationId)
    expect(operations).toHaveLength(3)
    expect(operations[2]).toBe(operations[1])
  })

  it('removes one, and keeps the corrections when going back and forth', async () => {
    await open()
    await write('150 almuerzo\n800 gasolina')
    await press(action())
    await press(rows()[1]!)
    const amount = q<HTMLInputElement>('.batch-editor input[inputmode="decimal"]')
    amount.value = '900'
    amount.dispatchEvent(new Event('input'))
    await flushPromises()
    await press(button('Listo'))
    await press(rows()[0]!)
    await press(button('Quitar'))
    await press(button('Volver a escribir'))
    expect(q<HTMLTextAreaElement>('.batch-text').value).toBe('800 gasolina')
    await press(action())
    expect(rows()).toHaveLength(1)
    expect(rows()[0]!.textContent).toContain('−L 900.00')
  })

  it('asks before losing what was written', async () => {
    const ui = await open()
    await write('150 almuerzo')
    await press(q('[aria-label="Cerrar"]'))
    const confirm = useConfirmStore()
    expect(confirm.state?.title).toBe('¿Salir sin guardar?')
    confirm.answer(false)
    await flushPromises()
    expect(ui.batchOpen).toBe(true)
    await write('')
    await press(q('[aria-label="Cerrar"]'))
    expect(ui.batchOpen).toBe(false)
  })
})
