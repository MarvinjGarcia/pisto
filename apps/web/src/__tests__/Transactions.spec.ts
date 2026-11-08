import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { computed, defineComponent, h } from 'vue'
import { createMemoryHistory, createRouter } from 'vue-router'
import type { Account } from '../lib/accounts'
import type { Category } from '../lib/categories'
import type { Movement, MovementFilters, MovementPage, MovementRevision } from '../lib/transactions'
import ConfirmDialog from '../components/ui/ConfirmDialog.vue'
import ToastRegion from '../components/ui/ToastRegion.vue'
import TransactionsView from '../modules/finance/transactions/TransactionsView.vue'
import { workspaceKey } from '../modules/finance/workspace'
import { useToastStore } from '../stores/toasts'
import { useUiStore } from '../stores/ui'

const mocks = vi.hoisted(() => ({
  listAccounts: vi.fn<(ws: string) => Promise<Account[]>>(),
  listCategories: vi.fn<(ws: string) => Promise<Category[]>>(),
  listMovements: vi.fn<(ws: string, filters: MovementFilters) => Promise<MovementPage>>(),
  cancelMovement: vi.fn<(ws: string, id: string) => Promise<Movement>>(),
  restoreMovement: vi.fn<(ws: string, id: string) => Promise<Movement>>(),
  getMovementRevisions: vi.fn<(ws: string, id: string) => Promise<MovementRevision[]>>(),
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

const owner = { id: 'ws', name: 'Personal', base_currency: 'HNL', role: 'owner' }
const viewer = { ...owner, role: 'viewer' }
const cash: Account = {
  id: 'cash',
  workspace_id: 'ws',
  name: 'Efectivo',
  kind: 'cash',
  currency: 'HNL',
  include_in_total: true,
  balance_minor: '0',
}
const food: Category = {
  id: 'food',
  workspace_id: 'ws',
  name: 'Comida',
  kind: 'expense',
  color: '#EB6834',
  icon: 'utensils',
}
const day = (offset: number, hour = 12) => new Date(2026, 9, 10 + offset, hour).toISOString()
const movement = (id: string, changes: Partial<Movement> = {}): Movement => ({
  id,
  kind: 'expense',
  category_id: 'food',
  category_name: 'Comida',
  occurred_at: day(-1),
  note: `Nota ${id}`,
  deleted_at: null,
  entries: [
    { account_id: 'cash', account_name: 'Efectivo', currency: 'HNL', amount_minor: '-1250' },
  ],
  ...changes,
})
const page = (items: Movement[], total = items.length): MovementPage => ({
  items,
  total,
  limit: 25,
  offset: 0,
  summary: [{ currency: 'HNL', income_minor: '2800000', expense_minor: '1250' }],
})

let wrapper: VueWrapper | undefined
async function mountView(workspace = owner, path = '/dashboard/transactions') {
  const router = createRouter({
    history: createMemoryHistory(),
    routes: [{ path: '/dashboard/transactions', component: { template: '<div />' } }],
  })
  await router.push(path)
  const Host = defineComponent({
    setup: () => () => [h(TransactionsView), h(ConfirmDialog), h(ToastRegion)],
  })
  wrapper = mount(Host, {
    attachTo: document.body,
    global: {
      plugins: [router],
      provide: { [workspaceKey as symbol]: computed(() => workspace) },
    },
  })
  await flushPromises()
  return wrapper
}
const text = () => document.body.textContent ?? ''
const click = async (label: string | RegExp, scope: ParentNode = document.body) => {
  const button = [...scope.querySelectorAll<HTMLElement>('button, a')].find((node) =>
    typeof label === 'string'
      ? node.textContent?.trim() === label
      : label.test(node.textContent ?? ''),
  )
  if (!button) throw new Error(`No hay un botón «${String(label)}»`)
  button.click()
  await flushPromises()
}

beforeEach(() => {
  setActivePinia(createPinia())
  vi.clearAllMocks()
  mocks.listAccounts.mockResolvedValue([cash])
  mocks.listCategories.mockResolvedValue([food])
  mocks.listMovements.mockResolvedValue(
    page([movement('a'), movement('b', { occurred_at: day(-2) })]),
  )
  mocks.cancelMovement.mockResolvedValue(movement('a', { deleted_at: day(0) }))
  mocks.restoreMovement.mockResolvedValue(movement('a'))
  mocks.getMovementRevisions.mockResolvedValue([])
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  vi.useRealTimers()
  document.body.innerHTML = ''
})

describe('Movimientos', () => {
  it('shows included balances by currency and the selected account balance when filtered', async () => {
    mocks.listAccounts.mockResolvedValue([
      { ...cash, balance_minor: '12345' },
      { ...cash, id: 'bank', name: 'Banco', balance_minor: '2000' },
      { ...cash, id: 'apart', name: 'Aparte', include_in_total: false, balance_minor: '90000' },
    ])
    await mountView()
    expect(wrapper!.get('[aria-label="Saldo de cuentas"]').text()).toContain('L 143.45')
    expect(wrapper!.get('[aria-label="Saldo de cuentas"]').text()).not.toContain('900.00')
    await click('Filtros')
    const select = document.body.querySelector<HTMLSelectElement>('.sheet select')!
    select.value = 'apart'
    select.dispatchEvent(new Event('change'))
    await click('Aplicar')
    expect(wrapper!.get('[aria-label="Saldo de cuentas"]').text()).toContain('Aparte · HNL')
    expect(wrapper!.get('[aria-label="Saldo de cuentas"]').text()).toContain('L 900.00')
  })

  it('groups by day, with the title, category line, signed amount and the totals', async () => {
    await mountView()
    expect(wrapper!.text()).toContain('Nota a')
    expect(wrapper!.text()).toContain('Comida · Efectivo')
    expect(wrapper!.text()).toContain('−L 12.50')
    expect(wrapper!.text()).toContain('Ingresos L 28,000.00')
    expect(wrapper!.text()).toContain('Gastos L 12.50')
    expect(wrapper!.findAll('.day-head')).toHaveLength(2)
    expect(wrapper!.findAll('.movement-row')).toHaveLength(2)
    expect(wrapper!.text()).toContain('2 movimientos en total')
  })

  it('searches after a pause, with the trimmed text, and clears', async () => {
    vi.useFakeTimers()
    await mountView()
    const input = wrapper!.get<HTMLInputElement>('#movement-search')
    await input.setValue('  peña ')
    vi.advanceTimersByTime(300)
    expect(mocks.listMovements.mock.calls.filter(([, f]) => f.q)).toHaveLength(0)
    vi.advanceTimersByTime(100)
    await flushPromises()
    expect(mocks.listMovements).toHaveBeenLastCalledWith(
      'ws',
      expect.objectContaining({ q: 'peña', offset: 0 }),
      expect.anything(),
    )
    await wrapper!.get('[aria-label="Borrar búsqueda"]').trigger('click')
    await flushPromises()
    expect(mocks.listMovements.mock.lastCall![1].q).toBeUndefined()
    expect(input.element.value).toBe('')
  })

  it('filters by kind and by the filter sheet, and counts what is active', async () => {
    await mountView()
    await wrapper!
      .findAll('.chip')
      .find((chip) => chip.text() === 'Gastos')!
      .trigger('click')
    await flushPromises()
    expect(mocks.listMovements.mock.lastCall![1].kind).toBe('expense')
    await click('Filtros')
    const select = document.body.querySelector<HTMLSelectElement>('.sheet select')!
    select.value = 'cash'
    select.dispatchEvent(new Event('change'))
    await click('Aplicar')
    expect(mocks.listMovements.mock.lastCall![1]).toMatchObject({
      kind: 'expense',
      accountId: 'cash',
    })
    expect(wrapper!.text()).toContain('Filtros · 1')
  })

  it('explains an empty search, and an empty space', async () => {
    mocks.listMovements.mockResolvedValue({ ...page([]), summary: [] })
    await mountView()
    expect(wrapper!.text()).toContain('Aún no hay movimientos')
    expect(wrapper!.text()).toContain('Registrar mi primer movimiento')
    vi.useFakeTimers()
    await wrapper!.get('#movement-search').setValue('zzz')
    vi.advanceTimersByTime(400)
    await flushPromises()
    expect(wrapper!.text()).toContain('No encontramos movimientos con «zzz».')
    await click('Borrar búsqueda')
    expect(wrapper!.text()).toContain('Aún no hay movimientos')
  })

  it('loads more pages after the ones it has, without repeating', async () => {
    mocks.listMovements.mockResolvedValueOnce(page([movement('a')], 2))
    await mountView()
    mocks.listMovements.mockResolvedValueOnce(page([movement('b', { occurred_at: day(-2) })], 2))
    await click(/Cargar más \(1\)/)
    expect(mocks.listMovements.mock.lastCall![1]).toMatchObject({ offset: 1 })
    expect(wrapper!.findAll('.movement-row')).toHaveLength(2)
    expect(wrapper!.text()).not.toContain('Cargar más')
  })

  it('cancels with a confirmation, offers to undo, and restores', async () => {
    await mountView()
    await wrapper!.findAll('.movement-row')[0]!.trigger('click')
    await flushPromises()
    await click('Anular')
    expect(text()).toContain('Anular movimiento')
    expect(mocks.cancelMovement).not.toHaveBeenCalled()
    await click('Volver')
    expect(mocks.cancelMovement).not.toHaveBeenCalled()
    await click('Anular')
    await click('Anular', document.body.querySelector('[role="alertdialog"]') as HTMLElement)
    expect(mocks.cancelMovement).toHaveBeenCalledWith('ws', 'a', expect.anything())
    expect(text()).toContain('Movimiento anulado.')
    await click('Deshacer')
    expect(mocks.restoreMovement).toHaveBeenCalledWith('ws', 'a', expect.anything())
    expect(text()).toContain('Movimiento restaurado.')
  })

  it('shows a cancelled movement with "Restaurar" instead of "Anular"', async () => {
    mocks.listMovements.mockResolvedValue(page([movement('a', { deleted_at: day(0) })]))
    await mountView()
    await wrapper!.get('.movement-row').trigger('click')
    await flushPromises()
    const dialog = document.body.querySelector('[role="dialog"]') as HTMLElement
    expect(dialog.textContent).toContain('Restaurar')
    expect(dialog.textContent).not.toContain('Anular')
    await click('Restaurar', dialog)
    expect(mocks.restoreMovement).toHaveBeenCalledWith('ws', 'a', expect.anything())
  })

  it('tells the error when a cancellation fails and keeps the movement', async () => {
    mocks.cancelMovement.mockRejectedValue(
      new Error('No tienes permiso para modificar este espacio.'),
    )
    await mountView()
    await wrapper!.get('.movement-row').trigger('click')
    await flushPromises()
    await click('Anular')
    await click('Anular', document.body.querySelector('[role="alertdialog"]') as HTMLElement)
    expect(text()).toContain('No tienes permiso para modificar este espacio.')
    expect(useToastStore().toasts.some((toast) => toast.tone === 'error')).toBe(true)
  })

  it('opens the correction sheet from the detail', async () => {
    await mountView()
    const ui = useUiStore()
    await wrapper!.get('.movement-row').trigger('click')
    await flushPromises()
    await click('Corregir')
    expect(ui.sheetOpen).toBe(true)
    expect(ui.sheetMovement?.id).toBe('a')
  })

  it('gives a viewer no way to write', async () => {
    await mountView(viewer)
    expect(wrapper!.text()).not.toContain('Nuevo movimiento')
    await wrapper!.get('.movement-row').trigger('click')
    await flushPromises()
    const dialog = document.body.querySelector('[role="dialog"]') as HTMLElement
    expect(dialog.textContent).not.toContain('Corregir')
    expect(dialog.textContent).not.toContain('Anular')
    expect(dialog.textContent).toContain('Cambios')
  })

  it('shows the history of changes by name', async () => {
    mocks.getMovementRevisions.mockResolvedValue(
      (['cancel', 'restore', 'edit'] as const).map((action, index) => ({
        id: String(index),
        action,
        created_at: day(0),
        snapshot: {
          note: '',
          occurred_at: day(-1),
          entries: [{ account_id: 'cash', currency: 'HNL', amount_minor: '-1250' }],
        },
      })),
    )
    await mountView()
    await wrapper!.get('.movement-row').trigger('click')
    await flushPromises()
    await click('Cambios')
    for (const label of ['Anulación', 'Restauración', 'Corrección']) expect(text()).toContain(label)
  })

  it('refreshes quietly when something changed, and keeps the list if that fails', async () => {
    await mountView()
    const ui = useUiStore()
    const before = mocks.listMovements.mock.calls.length
    mocks.listMovements.mockRejectedValueOnce(new Error('Sin conexión'))
    ui.notifyChanged()
    await flushPromises()
    expect(mocks.listMovements.mock.calls.length).toBe(before + 1)
    expect(wrapper!.text()).toContain('Nota a')
    expect(wrapper!.text()).not.toContain('Sin conexión')
  })

  it('applies the filters that arrive in the address, from a chart', async () => {
    await mountView(
      owner,
      '/dashboard/transactions?kind=expense&categoryId=food&from=2026-10-01&to=2026-10-10',
    )
    expect(mocks.listMovements.mock.calls[0]![1]).toMatchObject({
      kind: 'expense',
      categoryId: 'food',
    })
    expect(mocks.listMovements.mock.calls[0]![1].from).toBeTruthy()
    expect(wrapper!.text()).toContain('Filtros · 3')
  })
})
