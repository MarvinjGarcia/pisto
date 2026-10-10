import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { computed } from 'vue'
import { createMemoryHistory, createRouter } from 'vue-router'
import type { Account } from '../lib/accounts'
import type { Category } from '../lib/categories'
import {
  parseBalanceSeries,
  parseStatistics,
  type BalanceSeries,
  type Statistics,
  type StatisticsFilters,
} from '../lib/statistics'
import type { Movement, MovementFilters, MovementPage } from '../lib/transactions'
import DashboardView from '../views/DashboardView.vue'
import { profileKey, workspaceKey } from '../modules/finance/workspace'
import { useUiStore } from '../stores/ui'

const mocks = vi.hoisted(() => ({
  listAccounts: vi.fn<(ws: string) => Promise<Account[]>>(),
  listCategories: vi.fn<(ws: string) => Promise<Category[]>>(),
  listMovements: vi.fn<(ws: string, filters: MovementFilters) => Promise<MovementPage>>(),
  getStatistics: vi.fn<(ws: string, filters: StatisticsFilters) => Promise<Statistics>>(),
  getBalanceSeries: vi.fn<(ws: string, filters: StatisticsFilters) => Promise<BalanceSeries>>(),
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
}))
vi.mock('../lib/statistics', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/statistics')>()),
  getStatistics: mocks.getStatistics,
  getBalanceSeries: mocks.getBalanceSeries,
}))

const workspace = { id: 'ws', name: 'Personal', base_currency: 'HNL', role: 'owner' }
const account = (
  id: string,
  name: string,
  currency: string,
  balance: string,
  changes: Partial<Account> = {},
): Account => ({
  id,
  workspace_id: 'ws',
  name,
  kind: 'cash',
  currency,
  include_in_total: true,
  balance_minor: balance,
  archived_at: null,
  ...changes,
})
const month = () =>
  parseStatistics({
    timezone: 'America/Tegucigalpa',
    from: '2026-10-01',
    to: '2026-10-10',
    granularity: 'month',
    totals: [{ currency: 'HNL', income: '2800000', expense: '900000', net: '1900000', count: 4 }],
    series: [],
    categories: [
      { currency: 'HNL', kind: 'expense', id: 'home', name: 'Hogar', amount: '900000', count: 2 },
    ],
    previous: {
      from: '2026-09-01',
      to: '2026-09-10',
      totals: [{ currency: 'HNL', income: '2800000', expense: '300000', net: '2500000', count: 4 }],
      categories: [],
    },
  })
const days = () =>
  parseStatistics({
    timezone: 'America/Tegucigalpa',
    from: '2026-09-11',
    to: '2026-10-10',
    granularity: 'day',
    totals: [{ currency: 'HNL', income: '0', expense: '300000', net: '-300000', count: 3 }],
    series: [
      { period: '2026-10-09', currency: 'HNL', income: '0', expense: '100000', net: '-100000' },
      { period: '2026-10-10', currency: 'HNL', income: '0', expense: '200000', net: '-200000' },
    ],
    categories: [],
    previous: null,
  })
const balance = () =>
  parseBalanceSeries({
    series: [
      {
        currency: 'HNL',
        start: '1000000',
        points: [
          { period: '2026-10-09', end: '2026-10-09', balance: '1100000' },
          { period: '2026-10-10', end: '2026-10-10', balance: '1244100' },
        ],
      },
    ],
  })
const recent: Movement = {
  id: 'm1',
  kind: 'expense',
  category_id: 'home',
  category_name: 'Hogar',
  occurred_at: new Date(2026, 9, 9, 12).toISOString(),
  note: 'Alquiler',
  deleted_at: null,
  entries: [
    { account_id: 'cash', account_name: 'Efectivo', currency: 'HNL', amount_minor: '-800000' },
  ],
}

let wrapper: VueWrapper | undefined
let router: ReturnType<typeof createRouter>
async function mountView(name = 'Marvin García') {
  router = createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/dashboard', component: { template: '<div />' } },
      { path: '/dashboard/transactions', component: { template: '<div />' } },
      { path: '/dashboard/accounts', component: { template: '<div />' } },
    ],
  })
  await router.push('/dashboard')
  wrapper = mount(DashboardView, {
    attachTo: document.body,
    global: {
      plugins: [router],
      provide: {
        [workspaceKey as symbol]: computed(() => workspace),
        [profileKey as symbol]: computed(() => ({ name, email: 'a@b.invalid' })),
      },
    },
  })
  await flushPromises()
  return wrapper
}

beforeEach(() => {
  setActivePinia(createPinia())
  vi.clearAllMocks()
  localStorage.clear()
  mocks.listAccounts.mockResolvedValue([
    account('cash', 'Efectivo', 'HNL', '10000'),
    account('bank', 'Banco', 'HNL', '250000'),
    account('apart', 'Aparte', 'HNL', '99900', { include_in_total: false }),
    account('old', 'Vieja', 'HNL', '5000', { archived_at: '2026-01-01' }),
    account('usd', 'Dólares', 'USD', '120000'),
  ])
  mocks.listCategories.mockResolvedValue([])
  mocks.listMovements.mockResolvedValue({
    items: [recent],
    total: 1,
    limit: 5,
    offset: 0,
    summary: [],
  })
  mocks.getStatistics.mockImplementation(async (_ws, filters) =>
    filters.granularity === 'day' ? days() : month(),
  )
  mocks.getBalanceSeries.mockResolvedValue(balance())
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
})

describe('Inicio', () => {
  it('greets by first name and totals only what is included, per currency', async () => {
    await mountView()
    expect(wrapper!.get('h1').text()).toBe('Hola, Marvin')
    // 100.00 + 2,500.00 + 50.00 de la cuenta archivada; «Aparte» no suma.
    expect(wrapper!.get('.balance-figure').attributes('aria-label')).toBe('Saldo total L 2,650.00')
    expect(wrapper!.get('.balance-delta').text()).toBe('↑ L 2,441.00 en 30 días')
  })

  it('switches currency without mixing balances', async () => {
    await mountView()
    await wrapper!.findAll('input[name="currency"]')[1]!.setValue(true)
    expect(wrapper!.get('.balance-figure').attributes('aria-label')).toBe('Saldo total $1,200.00')
  })

  it('shows the month with its variation, the daily bars, the categories and the accounts', async () => {
    await mountView()
    expect(wrapper!.get('.trio').text()).toContain('L 28,000.00')
    expect(wrapper!.get('.trio').text()).toContain('↑ 200.0 %')
    expect(wrapper!.text()).toContain('L 3,000.00 en gastos')
    expect(wrapper!.get('.donut').attributes('aria-label')).toContain('Hogar 100.0 %')
    const strip = wrapper!.get('.account-strip').text()
    expect(strip).toContain('Efectivo')
    expect(strip).not.toContain('Vieja')
  })

  it('lists the latest movements and opens the full list', async () => {
    await mountView()
    expect(wrapper!.get('.movement-list').text()).toContain('Alquiler')
    expect(wrapper!.get('.movement-list').text()).toContain('−L 8,000.00')
    await wrapper!.get('.movement-row').trigger('click')
    await flushPromises()
    expect(router.currentRoute.value.path).toBe('/dashboard/transactions')
  })

  it('hides every amount on request, and remembers it', async () => {
    await mountView()
    await wrapper!.get('[aria-label="Ocultar saldos"]').trigger('click')
    expect(wrapper!.get('.balance-figure').attributes('aria-label')).toBe('Saldo total oculto')
    expect(wrapper!.text()).not.toContain('2,650')
    expect(wrapper!.get('.trio').text()).toContain('••••')
    expect(localStorage.getItem('pisto.hideBalances')).toBe('1')
    await wrapper!.get('[aria-label="Mostrar saldos"]').trigger('click')
    expect(wrapper!.get('.balance-figure').attributes('aria-label')).toBe('Saldo total L 2,650.00')
  })

  it('opens a category in Movimientos filtered by this month', async () => {
    await mountView()
    await wrapper!.get('.breakdown-row').trigger('click')
    await flushPromises()
    expect(router.currentRoute.value.query).toMatchObject({ kind: 'expense', categoryId: 'home' })
  })

  it('keeps the rest of the screen when a chart cannot load', async () => {
    mocks.getBalanceSeries.mockRejectedValue(new Error('x'))
    await mountView()
    expect(wrapper!.get('.balance-figure').attributes('aria-label')).toBe('Saldo total L 2,650.00')
    expect(wrapper!.text()).toContain('No pudimos cargar todas las gráficas.')
    expect(wrapper!.find('.sparkline').exists()).toBe(false)
  })

  it('guides a new space to create its first account', async () => {
    mocks.listAccounts.mockResolvedValue([])
    await mountView()
    expect(wrapper!.text()).toContain('Aún no tienes cuentas en este espacio.')
    expect(wrapper!.get('a[href="/dashboard/accounts"]').text()).toBe('Ir a Cuentas')
  })

  it('reports a failure of the accounts, with a retry', async () => {
    mocks.listAccounts.mockRejectedValueOnce(new Error('Tu sesión no es válida.'))
    await mountView()
    expect(wrapper!.get('[role="alert"]').text()).toContain('Tu sesión no es válida.')
    await wrapper!
      .findAll('button')
      .find((b) => b.text() === 'Reintentar')!
      .trigger('click')
    await flushPromises()
    expect(wrapper!.find('.balance-figure').exists()).toBe(true)
  })

  it('refreshes quietly after a change, and keeps what it shows if that fails', async () => {
    await mountView()
    mocks.listAccounts.mockRejectedValueOnce(new Error('Sin conexión'))
    useUiStore().notifyChanged()
    await flushPromises()
    expect(wrapper!.get('.balance-figure').attributes('aria-label')).toBe('Saldo total L 2,650.00')
    expect(wrapper!.find('[role="alert"]').exists()).toBe(false)
  })

  it('draws a pair of exact figures from huge balances', async () => {
    mocks.listAccounts.mockResolvedValue([account('big', 'Grande', 'HNL', '9007199254740991')])
    await mountView()
    expect(wrapper!.get('.balance-figure').attributes('aria-label')).toBe(
      'Saldo total L 90,071,992,547,409.91',
    )
  })
})
