import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { computed } from 'vue'
import { createMemoryHistory, createRouter } from 'vue-router'
import type { Account } from '../lib/accounts'
import type { Category } from '../lib/categories'
import { listPending, type PendingMovement } from '../lib/inbox'
import {
  parseBalanceSeries,
  parseStatistics,
  type BalanceSeries,
  type Statistics,
  type StatisticsFilters,
} from '../lib/statistics'
import type { Movement, MovementFilters, MovementPage } from '../lib/transactions'
import DashboardView from '../views/DashboardView.vue'
import { workspaceKey } from '../modules/finance/workspace'
import { useInboxStore } from '../stores/inbox'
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
vi.mock('../lib/inbox', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/inbox')>()),
  listPending: vi.fn<typeof listPending>(),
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
async function mountView() {
  router = createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/dashboard', component: { template: '<div />' } },
      { path: '/dashboard/transactions', component: { template: '<div />' } },
      { path: '/dashboard/accounts', component: { template: '<div />' } },
      { path: '/dashboard/statistics', component: { template: '<div />' } },
      { path: '/dashboard/pending', component: { template: '<div />' } },
    ],
  })
  await router.push('/dashboard')
  wrapper = mount(DashboardView, {
    attachTo: document.body,
    global: {
      plugins: [router],
      provide: {
        [workspaceKey as symbol]: computed(() => workspace),
      },
    },
  })
  await flushPromises()
  return wrapper
}

beforeEach(() => {
  vi.useFakeTimers({ toFake: ['Date'], now: new Date(2026, 9, 10, 9) })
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
  mocks.getStatistics.mockResolvedValue(month())
  mocks.getBalanceSeries.mockResolvedValue(balance())
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
  vi.useRealTimers()
})

describe('Billetera', () => {
  const figure = () => wrapper!.get('.balance-figure').attributes('aria-label')
  const front = () => wrapper!.get('.wallet-slot.is-front').text()
  const press = async (label: string) => {
    await wrapper!
      .findAll('button')
      .find((b) => b.text() === label)!
      .trigger('click')
    await flushPromises()
  }

  it('totals only what is included, per currency, and says how the month is going', async () => {
    await mountView()
    // 100.00 + 2,500.00 + 50.00 de la cuenta archivada; «Aparte» no suma.
    expect(figure()).toBe('Saldo total L 2,650.00')
    expect(wrapper!.get('.month-pill').text()).toBe('Te quedan L 19,000.00 de octubre')
    expect(wrapper!.get('.balance-delta').text()).toBe('↑ L 2,441.00')
    expect(mocks.getStatistics.mock.calls[0]![1]).toMatchObject({
      from: '2026-10-01',
      to: '2026-10-10',
    })
  })

  it('switches currency without mixing balances', async () => {
    await mountView()
    await wrapper!.findAll('input[name="currency"]')[1]!.setValue(true)
    expect(figure()).toBe('Saldo total $1,200.00')
  })

  it('puts in front the account with the most money, and remembers the one you pick', async () => {
    await mountView()
    expect(front()).toContain('Banco')
    expect(front()).toContain('2,500.00')
    expect(wrapper!.get('.wallet').text()).not.toContain('Vieja')
    expect(wrapper!.get('.home-recent-of').text()).toBe('Banco')
    await wrapper!
      .findAll('.card-strip')
      .find((b) => b.text().includes('Efectivo'))!
      .trigger('click')
    await flushPromises()
    expect(front()).toContain('Efectivo')
    expect(localStorage.getItem('pisto.frontAccount.ws')).toBe('cash')
    expect(mocks.listMovements.mock.calls.some(([, f]) => f.accountId === 'cash')).toBe(true)
    expect(wrapper!.get('.home-recent-of').text()).toBe('Efectivo')
  })

  it('moves the deck with the arrows and opens it to see them all', async () => {
    await mountView()
    const before = front()
    await wrapper!.get('.is-front .card-open').trigger('keydown', { key: 'ArrowRight' })
    await flushPromises()
    expect(front()).not.toBe(before)
    await wrapper!.get('.is-front .card-pill').trigger('click')
    await flushPromises()
    expect(wrapper!.get('.wallet').classes()).toContain('is-expanded')
    expect(wrapper!.text()).toContain('Nueva cuenta')
    expect(wrapper!.text()).toContain('Una archivada también suma: L 50.00')
    await wrapper!.get('.wallet').trigger('keydown', { key: 'Escape' })
    expect(wrapper!.get('.wallet').classes()).not.toContain('is-expanded')
  })

  it('starts a transfer from the account in front', async () => {
    await mountView()
    await press('Transferir')
    const ui = useUiStore()
    expect(ui.sheetOpen).toBe(true)
    expect(ui.sheetPreset).toMatchObject({ kind: 'transfer', accountId: 'bank' })
  })

  it('pays a credit card from another account', async () => {
    mocks.listAccounts.mockResolvedValue([
      account('visa', 'Visa', 'HNL', '-5000', { kind: 'credit' }),
      account('bank', 'Banco', 'HNL', '250000'),
    ])
    localStorage.setItem('pisto.frontAccount.ws', 'visa')
    await mountView()
    expect(front()).toContain('Visa')
    await press('Pagar')
    expect(useUiStore().sheetPreset).toEqual({
      kind: 'transfer',
      accountId: 'bank',
      destinationId: 'visa',
    })
  })

  it('lists its latest movements and opens the one you tap, without leaving', async () => {
    await mountView()
    expect(wrapper!.get('.movement-list').text()).toContain('Alquiler')
    expect(wrapper!.get('.movement-list').text()).toContain('−L 8,000.00')
    await wrapper!.get('.movement-row').trigger('click')
    await flushPromises()
    expect(router.currentRoute.value.path).toBe('/dashboard')
    const receipt = document.body.querySelector('.receipt')!
    expect(receipt.querySelector('.receipt-amount')!.textContent).toContain('−L 8,000.00')
    ;[...receipt.querySelectorAll('button')]
      .find((b) => b.textContent?.trim() === 'Corregir')!
      .click()
    await flushPromises()
    expect(useUiStore().sheetMovement?.id).toBe('m1')
  })

  it('announces the bank notices, with what they add up to, only when there are any', async () => {
    await mountView()
    expect(wrapper!.find('.pending-banner').exists()).toBe(false)
    const item = { kind: 'expense', amount_minor: '80000', currency: 'HNL' } as PendingMovement
    vi.mocked(listPending).mockResolvedValue([
      { ...item, id: 'a' },
      { ...item, id: 'b', amount_minor: '1000' },
      { ...item, id: 'c', amount_minor: '500', currency: 'USD' },
      { ...item, id: 'd', kind: 'income' },
    ])
    await useInboxStore().refresh('ws')
    await flushPromises()
    const banner = wrapper!.get('.pending-banner')
    expect(banner.text()).toContain('4 movimientos por confirmar')
    expect(banner.text()).toContain('L 810.00 en gastos')
    await wrapper!.get('[aria-label="Ocultar saldos"]').trigger('click')
    expect(banner.text()).toContain('•••• en gastos')
    await wrapper!.get('[aria-label="Mostrar saldos"]').trigger('click')
    await banner.trigger('click')
    await flushPromises()
    expect(router.currentRoute.value.path).toBe('/dashboard/pending')
  })

  it('hides every amount on request, and remembers it', async () => {
    await mountView()
    await wrapper!.get('[aria-label="Ocultar saldos"]').trigger('click')
    try {
      expect(figure()).toBe('Saldo total oculto')
      // Ni en los textos ni en lo que lee el lector de pantalla queda un importe.
      expect(wrapper!.html()).not.toMatch(/(?:L\s|\$)\d[\d,]*\.\d\d/)
      expect(localStorage.getItem('pisto.hideBalances')).toBe('1')
    } finally {
      await wrapper!.get('[aria-label="Mostrar saldos"]').trigger('click') // es global
    }
    expect(figure()).toBe('Saldo total L 2,650.00')
  })

  it('keeps the rest of the screen when the summary cannot load', async () => {
    mocks.getBalanceSeries.mockRejectedValue(new Error('x'))
    await mountView()
    expect(figure()).toBe('Saldo total L 2,650.00')
    expect(wrapper!.text()).toContain('No pudimos cargar todo el resumen.')
    expect(wrapper!.find('.sparkline').exists()).toBe(false)
  })

  it('guides a new space to create its first account', async () => {
    mocks.listAccounts.mockResolvedValue([])
    await mountView()
    expect(wrapper!.text()).toContain('Aún no tienes cuentas en este espacio.')
    expect(wrapper!.get('a[href="/dashboard/accounts?create=1"]').text()).toBe(
      'Crear mi primera cuenta',
    )
  })

  it('reports a failure of the accounts, with a retry', async () => {
    mocks.listAccounts.mockRejectedValueOnce(new Error('Tu sesión no es válida.'))
    await mountView()
    expect(wrapper!.get('[role="alert"]').text()).toContain('Tu sesión no es válida.')
    await press('Reintentar')
    expect(wrapper!.find('.balance-figure').exists()).toBe(true)
  })

  it('refreshes quietly after a change, and keeps what it shows if that fails', async () => {
    await mountView()
    mocks.listAccounts.mockRejectedValueOnce(new Error('Sin conexión'))
    useUiStore().notifyChanged()
    await flushPromises()
    expect(figure()).toBe('Saldo total L 2,650.00')
    expect(wrapper!.find('[role="alert"]').exists()).toBe(false)
  })

  it('keeps huge balances exact', async () => {
    mocks.listAccounts.mockResolvedValue([account('big', 'Grande', 'HNL', '9007199254740991')])
    await mountView()
    expect(figure()).toBe('Saldo total L 90,071,992,547,409.91')
  })
})
