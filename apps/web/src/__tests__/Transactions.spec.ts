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
let router: ReturnType<typeof createRouter>
async function mountView(workspace = owner, path = '/dashboard/transactions') {
  router = createRouter({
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
const q = <T extends HTMLElement>(selector: string) => document.body.querySelector<T>(selector)!
/** Lo que se pidió para la lista (los totales del mes piden uno solo). */
const asked = () => mocks.listMovements.mock.calls.map(([, f]) => f).filter((f) => f.limit !== 1)
/** Abre el filtro (con el teclado, como lo abriría Enter) y elige una opción. */
async function filterBy(name: string, option: string) {
  const trigger = [...document.body.querySelectorAll<HTMLElement>('.filter-open')].find((node) =>
    node.getAttribute('aria-label')?.startsWith(name),
  )!
  trigger.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true }))
  await flushPromises()
  const item = [...document.body.querySelectorAll<HTMLElement>('[role="menuitemradio"]')].find(
    (node) => node.textContent?.trim() === option,
  )!
  item.click()
  await flushPromises()
}
async function openSearch() {
  await wrapper!.get('[aria-label="Buscar movimientos"]').trigger('click')
  await flushPromises()
}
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
  it('says how the month is going, and shows only it when tapped', async () => {
    vi.useFakeTimers({ toFake: ['Date'], now: new Date(2026, 9, 10, 9) })
    await mountView()
    const totals = q('.movement-totals')
    expect(totals.textContent).toContain('Octubre')
    expect(totals.textContent).toContain('2 movimientos')
    expect(totals.textContent).toMatch(/Salió\s*L 12\.50/)
    expect(totals.textContent).toMatch(/Entró\s*L 28,000\.00/)
    q('.totals-title').click()
    await flushPromises()
    expect(router.currentRoute.value.query).toEqual({ from: '2026-10-01', to: '2026-10-10' })
    expect(q('.movement-totals').textContent).toContain('Quitar filtros')
    expect(text()).toContain('Este mes')
  })

  it('hides the totals on request; each movement keeps its amount', async () => {
    mocks.listMovements.mockResolvedValue(page([movement('a')]))
    await mountView()
    q('[aria-label="Ocultar saldos"]').click()
    try {
      await flushPromises()
      expect(q('.movement-totals').textContent).toContain('••••')
      expect(q('.movement-totals').textContent).not.toMatch(/\d\.\d\d/)
      expect(q('.movement-amount').textContent).toContain('12.50')
    } finally {
      q('[aria-label="Mostrar saldos"]').click() // es global
    }
  })

  it('groups by day in cards, with the title, the category, the account and the amount', async () => {
    await mountView()
    expect(wrapper!.findAll('.day-group')).toHaveLength(2)
    expect(wrapper!.findAll('.movement-row')).toHaveLength(2)
    const row = wrapper!.get('.movement-row').text()
    for (const part of ['Nota a', 'Comida', 'Efectivo', '−L 12.50']) expect(row).toContain(part)
  })

  it('searches after a pause, with the trimmed text, and clears', async () => {
    await mountView()
    await openSearch()
    vi.useFakeTimers()
    const input = wrapper!.get<HTMLInputElement>('#movement-search')
    await input.setValue('  peña ')
    vi.advanceTimersByTime(300)
    expect(asked().filter((f) => f.q)).toHaveLength(0)
    vi.advanceTimersByTime(100)
    await flushPromises()
    expect(asked().pop()).toMatchObject({ q: 'peña', offset: 0 })
    await wrapper!.get('[aria-label="Borrar búsqueda"]').trigger('click')
    await flushPromises()
    expect(asked().pop()!.q).toBeUndefined()
  })

  it('filters by kind and account from their menus, and keeps them in the address', async () => {
    await mountView()
    await filterBy('Tipo', 'Gastos')
    expect(asked().pop()!.kind).toBe('expense')
    await filterBy('Cuenta', 'Efectivo')
    expect(asked().pop()).toMatchObject({ kind: 'expense', accountId: 'cash' })
    expect(router.currentRoute.value.query).toEqual({ kind: 'expense', accountId: 'cash' })
    q('[aria-label="Quitar cuenta: Efectivo"]').click()
    await flushPromises()
    expect(asked().pop()!.accountId).toBeUndefined()
    await click('Quitar filtros')
    expect(asked().pop()!.kind).toBeUndefined()
    expect(router.currentRoute.value.query).toEqual({})
  })

  it('shows the cancelled ones only when asked', async () => {
    await mountView()
    expect(asked().pop()!.includeCancelled).toBe(false)
    await click('Anulados')
    expect(asked().pop()!.includeCancelled).toBe(true)
    expect(router.currentRoute.value.query).toEqual({ cancelled: '1' })
  })

  it('explains an empty search, and an empty space', async () => {
    mocks.listMovements.mockResolvedValue({ ...page([]), summary: [] })
    await mountView()
    expect(wrapper!.text()).toContain('Aún no hay movimientos')
    expect(wrapper!.text()).toContain('Registrar mi primer movimiento')
    await openSearch()
    vi.useFakeTimers()
    await wrapper!.get('#movement-search').setValue('zzz')
    vi.advanceTimersByTime(400)
    await flushPromises()
    expect(wrapper!.text()).toContain('No encontramos movimientos con «zzz».')
    await click('Borrar búsqueda')
    expect(wrapper!.text()).toContain('Aún no hay movimientos')
  })

  it('loads more pages after the ones it has, without repeating', async () => {
    mocks.listMovements.mockImplementation(async (_ws, { offset }) =>
      offset ? page([movement('b', { occurred_at: day(-2) })], 2) : page([movement('a')], 2),
    )
    await mountView()
    await click(/Cargar más \(1\)/)
    expect(asked().pop()).toMatchObject({ offset: 1 })
    expect(wrapper!.findAll('.movement-row')).toHaveLength(2)
    expect(wrapper!.text()).not.toContain('Cargar más')
  })

  it('folds the balance adjustments of a day into one line', async () => {
    const adjustment = (id: string, amount: string) =>
      movement(id, {
        note: 'Ajuste de saldo',
        category_id: null,
        category_name: null,
        entries: [
          { account_id: 'cash', account_name: 'Efectivo', currency: 'HNL', amount_minor: amount },
        ],
      })
    mocks.listMovements.mockResolvedValue(
      page([movement('a'), adjustment('x', '-500'), adjustment('y', '-700')]),
    )
    await mountView()
    const joined = wrapper!.get('.movement-row[aria-expanded]')
    expect(joined.text()).toContain('2 ajustes')
    expect(joined.text()).toContain('−L 12.00')
    expect(q('.day-group .fold').hasAttribute('inert')).toBe(true)
    await joined.trigger('click')
    expect(joined.attributes('aria-expanded')).toBe('true')
    expect(q('.day-group .fold').textContent).toContain('−L 5.00')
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

  it('repeats a movement, and filters by its category from the receipt', async () => {
    await mountView()
    const ui = useUiStore()
    await wrapper!.get('.movement-row').trigger('click')
    await flushPromises()
    await click('Repetir')
    expect(ui.sheetTemplate?.id).toBe('a')
    expect(ui.sheetMovement).toBeNull()
    await wrapper!.get('.movement-row').trigger('click')
    await flushPromises()
    q('.receipt-link').click()
    await flushPromises()
    expect(router.currentRoute.value.query).toEqual({ kind: 'expense', categoryId: 'food' })
    expect(document.body.querySelector('.receipt')).toBeNull()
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
    const before = asked().length
    mocks.listMovements.mockRejectedValue(new Error('Sin conexión'))
    useUiStore().notifyChanged()
    await flushPromises()
    expect(asked()).toHaveLength(before + 1)
    expect(wrapper!.text()).toContain('Nota a')
    expect(wrapper!.text()).not.toContain('Sin conexión')
  })

  it('applies the filters that arrive in the address, from a chart', async () => {
    await mountView(
      owner,
      '/dashboard/transactions?kind=expense&categoryId=food&from=2026-10-01&to=2026-10-10',
    )
    expect(asked()[0]).toMatchObject({ kind: 'expense', categoryId: 'food' })
    expect(asked()[0]!.from).toBeTruthy()
    const set = wrapper!.findAll('.filter-chip.is-set').map((chip) => chip.text())
    expect(set).toEqual(['Gastos', '1 oct – 10 oct', 'Comida'])
  })
})
