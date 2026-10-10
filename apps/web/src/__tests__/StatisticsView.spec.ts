import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { computed } from 'vue'
import { createMemoryHistory, createRouter } from 'vue-router'
import type { Account } from '../lib/accounts'
import { parseStatistics, type Statistics, type StatisticsFilters } from '../lib/statistics'
import StatisticsView from '../modules/finance/statistics/StatisticsView.vue'
import { workspaceKey } from '../modules/finance/workspace'
import { useUiStore } from '../stores/ui'

const mocks = vi.hoisted(() => ({
  getStatistics: vi.fn<(ws: string, filters: StatisticsFilters) => Promise<Statistics>>(),
  listAccounts: vi.fn<(ws: string) => Promise<Account[]>>(),
}))
vi.mock('../lib/statistics', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/statistics')>()),
  getStatistics: mocks.getStatistics,
}))
vi.mock('../lib/accounts', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/accounts')>()),
  listAccounts: mocks.listAccounts,
}))

const workspace = { id: 'ws', name: 'Personal', base_currency: 'HNL', role: 'owner' }
const raw = (changes: Record<string, unknown> = {}) => ({
  timezone: 'America/Tegucigalpa',
  from: '2026-09-11',
  to: '2026-10-10',
  granularity: 'day',
  totals: [
    { currency: 'HNL', income: '2800000', expense: '1500000', net: '1300000', count: 12 },
    { currency: 'USD', income: '0', expense: '5000', net: '-5000', count: 1 },
  ],
  series: [
    { period: '2026-10-01', currency: 'HNL', income: '2800000', expense: '0', net: '2800000' },
    { period: '2026-10-02', currency: 'HNL', income: '0', expense: '1500000', net: '-1500000' },
    { period: '2026-10-03', currency: 'HNL', income: '0', expense: '0', net: '0' },
  ],
  categories: [
    { currency: 'HNL', kind: 'expense', id: 'home', name: 'Hogar', amount: '1000000', count: 2 },
    {
      currency: 'HNL',
      kind: 'expense',
      id: 'food',
      name: 'Alimentación',
      amount: '500000',
      count: 9,
    },
    { currency: 'HNL', kind: 'income', id: 'pay', name: 'Salario', amount: '2800000', count: 1 },
  ],
  previous: {
    from: '2026-08-12',
    to: '2026-09-10',
    totals: [{ currency: 'HNL', income: '3000000', expense: '1250000', net: '1750000', count: 10 }],
    categories: [],
  },
  ...changes,
})

let wrapper: VueWrapper | undefined
let router: ReturnType<typeof createRouter>
async function mountView() {
  router = createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/dashboard/statistics', component: { template: '<div />' } },
      { path: '/dashboard/transactions', component: { template: '<div />' } },
    ],
  })
  await router.push('/dashboard/statistics')
  wrapper = mount(StatisticsView, {
    attachTo: document.body,
    global: { plugins: [router], provide: { [workspaceKey as symbol]: computed(() => workspace) } },
  })
  await flushPromises()
  return wrapper
}
const chip = (label: string) => wrapper!.findAll('.chip').find((c) => c.text() === label)!
const lastFilters = () => mocks.getStatistics.mock.lastCall![1]

beforeEach(() => {
  setActivePinia(createPinia())
  vi.clearAllMocks()
  mocks.getStatistics.mockResolvedValue(parseStatistics(raw()))
  mocks.listAccounts.mockResolvedValue([
    {
      id: 'cash',
      workspace_id: 'ws',
      name: 'Efectivo',
      kind: 'cash',
      currency: 'HNL',
      include_in_total: true,
      balance_minor: '0',
    },
  ])
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
})

describe('Estadísticas', () => {
  it('starts with the last 30 days, daily, compared with the previous period', async () => {
    await mountView()
    const filters = lastFilters()
    expect(filters).toMatchObject({ granularity: 'day', compare: 'previous' })
    expect(filters.from).toMatch(/^\d{4}-\d{2}-\d{2}$/)
    expect(wrapper!.find('.chip.is-selected').text()).toBe('30 días')
  })

  it('shows the exact expense, the variation and the previous period', async () => {
    await mountView()
    expect(wrapper!.get('.stats-headline').text()).toBe('L 15,000.00')
    expect(wrapper!.get('.stats-delta').text()).toBe('↑ 20.0 % más que el período anterior')
    expect(wrapper!.text()).toContain('Período anterior: 12 ago – 10 sept')
    const trio = wrapper!.get('.trio').text()
    expect(trio).toContain('L 28,000.00')
    expect(trio).toContain('↓ 6.7 %') // ingresos: 28,000 frente a 30,000
    expect(trio).toContain('+L 13,000.00')
  })

  it('does not invent a percentage without a base to compare with', async () => {
    mocks.getStatistics.mockResolvedValue(
      parseStatistics(
        raw({ previous: { from: '2026-08-12', to: '2026-09-10', totals: [], categories: [] } }),
      ),
    )
    await mountView()
    expect(wrapper!.get('.stats-delta').text()).toBe(
      'Sin gastos en el período anterior para comparar.',
    )
  })

  it('draws a pair of bars per bucket, selectable, with the detail below', async () => {
    await mountView()
    const columns = wrapper!.findAll('.flow-col')
    expect(columns).toHaveLength(3)
    expect(columns[1]!.attributes('aria-label')).toContain('ingresos L 0.00, gastos L 15,000.00')
    expect(wrapper!.text()).toContain('Elige una barra')
    await columns[1]!.trigger('click')
    expect(columns[1]!.attributes('aria-pressed')).toBe('true')
    expect(wrapper!.get('.readout').text()).toContain('Gastos L 15,000.00')
    expect(wrapper!.get('.readout').text()).toContain('Neto −L 15,000.00')
    await columns[1]!.trigger('click')
    expect(wrapper!.text()).toContain('Elige una barra')
  })

  it('can be read as a table', async () => {
    await mountView()
    expect(wrapper!.find('table').exists()).toBe(false)
    await wrapper!
      .findAll('button')
      .find((b) => b.text().includes('Ver como tabla'))!
      .trigger('click')
    const rows = wrapper!.findAll('tbody tr')
    expect(rows).toHaveLength(3)
    expect(rows[0]!.text()).toContain('L 28,000.00')
  })

  it('changes period, account and currency, keeping the report visible while it loads', async () => {
    await mountView()
    await chip('Este mes').trigger('click')
    await flushPromises()
    expect(wrapper!.find('.chip.is-selected').text()).toBe('Este mes')
    expect(lastFilters().from!.endsWith('-01')).toBe(true)
    const select = wrapper!.get('select')
    await select.setValue('cash')
    await flushPromises()
    expect(lastFilters().accountId).toBe('cash')
    await wrapper!.findAll('input[name="stats-currency"]')[1]!.setValue(true)
    expect(wrapper!.get('.stats-headline').text()).toBe('$50.00')
  })

  it('validates a custom range before asking', async () => {
    await mountView()
    await chip('Otro…').trigger('click')
    await wrapper!.get('form.range-form').trigger('submit')
    expect(wrapper!.text()).toContain('Elige las dos fechas.')
    const [from, to] = wrapper!.findAll('input[type="date"]')
    await from!.setValue('2026-10-10')
    await to!.setValue('2026-10-01')
    await wrapper!.get('form.range-form').trigger('submit')
    expect(wrapper!.text()).toContain('La fecha inicial no puede ser posterior a la final.')
    const calls = mocks.getStatistics.mock.calls.length
    await to!.setValue('2026-10-20')
    await wrapper!.get('form.range-form').trigger('submit')
    await flushPromises()
    expect(mocks.getStatistics.mock.calls.length).toBe(calls + 1)
    expect(lastFilters()).toMatchObject({ from: '2026-10-10', to: '2026-10-20' })
  })

  it('groups the categories and opens one in Movimientos with the filters of the report', async () => {
    await mountView()
    expect(wrapper!.get('.donut').attributes('aria-label')).toContain('Hogar 66.7 %')
    await wrapper!.findAll('.breakdown-row')[0]!.trigger('click')
    await flushPromises()
    expect(router.currentRoute.value.path).toBe('/dashboard/transactions')
    expect(router.currentRoute.value.query).toMatchObject({ kind: 'expense', categoryId: 'home' })
    expect(router.currentRoute.value.query.from).toBeTruthy()
  })

  it('switches the breakdown to income', async () => {
    await mountView()
    await wrapper!.findAll('input[name="stats-kind"]')[1]!.setValue(true)
    expect(wrapper!.get('.breakdown').text()).toContain('Salario')
  })

  it('explains an empty period and an error, and keeps nothing stale', async () => {
    mocks.getStatistics.mockResolvedValueOnce(
      parseStatistics(raw({ totals: [], series: [], categories: [], previous: null })),
    )
    await mountView()
    expect(wrapper!.text()).toContain('No hay ingresos o gastos en este período.')
    mocks.getStatistics.mockRejectedValueOnce(new Error('No pudimos cargar las estadísticas.'))
    await chip('7 días').trigger('click')
    await flushPromises()
    expect(wrapper!.get('[role="alert"]').text()).toContain('No pudimos cargar las estadísticas.')
    expect(wrapper!.find('.stats-headline').exists()).toBe(false)
    mocks.getStatistics.mockResolvedValueOnce(parseStatistics(raw()))
    await wrapper!
      .findAll('button')
      .find((b) => b.text() === 'Reintentar')!
      .trigger('click')
    await flushPromises()
    expect(wrapper!.get('.stats-headline').text()).toBe('L 15,000.00')
  })

  it('refreshes by itself when something changed elsewhere', async () => {
    await mountView()
    const before = mocks.getStatistics.mock.calls.length
    useUiStore().notifyChanged()
    await flushPromises()
    expect(mocks.getStatistics.mock.calls.length).toBe(before + 1)
  })
})
