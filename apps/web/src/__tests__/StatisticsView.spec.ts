import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { computed } from 'vue'
import { createMemoryHistory, createRouter } from 'vue-router'
import type { Account } from '../lib/accounts'
import { ApiError } from '../lib/api'
import type { Category } from '../lib/categories'
import {
  parseStatistics,
  type CategoryNotes,
  type CategoryNotesFilters,
  type Statistics,
  type StatisticsFilters,
} from '../lib/statistics'
import StatisticsView from '../modules/finance/statistics/StatisticsView.vue'
import { workspaceKey } from '../modules/finance/workspace'
import { useUiStore } from '../stores/ui'

const mocks = vi.hoisted(() => ({
  getStatistics: vi.fn<(ws: string, filters: StatisticsFilters) => Promise<Statistics>>(),
  getCategoryNotes: vi.fn<(ws: string, filters: CategoryNotesFilters) => Promise<CategoryNotes>>(),
  listAccounts: vi.fn<(ws: string) => Promise<Account[]>>(),
  listCategories: vi.fn<(ws: string) => Promise<Category[]>>(),
}))
vi.mock('../lib/statistics', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/statistics')>()),
  getStatistics: mocks.getStatistics,
  getCategoryNotes: mocks.getCategoryNotes,
}))
vi.mock('../lib/accounts', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/accounts')>()),
  listAccounts: mocks.listAccounts,
}))
vi.mock('../lib/categories', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/categories')>()),
  listCategories: mocks.listCategories,
}))

const workspace = { id: 'ws', name: 'Personal', base_currency: 'HNL', role: 'owner' }
const cat = (id: string, name: string, kind: string, amount: string, count = 1) => ({
  currency: 'HNL',
  kind,
  id,
  name,
  amount,
  count,
})
const money = (expense: string, income: string, currency = 'HNL', count = 5) => ({
  currency,
  income,
  expense,
  net: String(BigInt(income) - BigInt(expense)),
  count,
})
const raw = (filters: StatisticsFilters, changes: Record<string, unknown>) => ({
  timezone: 'America/Tegucigalpa',
  previous: null,
  series: [],
  categories: [],
  totals: [],
  ...filters,
  ...changes,
})
/** Lo de octubre hasta el 10, lo de septiembre hasta el 10 y septiembre entero. */
const now = {
  totals: [money('1500000', '2800000')],
  series: [
    { period: '2026-10-01', ...money('0', '2800000') },
    { period: '2026-10-02', ...money('1500000', '0') },
  ],
  categories: [
    cat('home', 'Hogar', 'expense', '1000000', 2),
    cat('food', 'Alimentación', 'expense', '500000', 9),
    cat('pay', 'Salario', 'income', '2800000'),
  ],
}
const before = {
  totals: [money('1250000', '3000000')],
  categories: [cat('home', 'Hogar', 'expense', '1086000')],
}
const wholeBefore = {
  totals: [money('2000000', '3000000')],
  series: [{ period: '2026-09-05', ...money('2000000', '0') }],
}
const bars = {
  totals: [money('5000000', '9000000')],
  series: [
    { period: '2026-05-01', ...money('750000', '0') },
    { period: '2026-10-01', ...money('1500000', '2800000') },
  ],
}
type Answer = (filters: StatisticsFilters) => Record<string, unknown> | Error
const usual: Answer = ({ from, to, granularity }) =>
  granularity === 'day'
    ? from === '2026-09-01'
      ? wholeBefore
      : now
    : from === '2026-09-01' && to === '2026-09-10'
      ? before
      : bars
const answer = (reply: Answer) =>
  mocks.getStatistics.mockImplementation(async (_ws, filters) => {
    const value = reply(filters)
    if (value instanceof Error) throw value
    return parseStatistics(raw(filters, value))
  })
const account = (id: string, name: string, changes: Partial<Account> = {}): Account => ({
  id,
  workspace_id: 'ws',
  name,
  kind: 'cash',
  currency: 'HNL',
  include_in_total: true,
  balance_minor: '0',
  ...changes,
})

let wrapper: VueWrapper | undefined
let router: ReturnType<typeof createRouter>
async function mountView(path = '/dashboard/statistics') {
  router = createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/dashboard/statistics', component: { template: '<div />' } },
      { path: '/dashboard/transactions', component: { template: '<div />' } },
    ],
  })
  await router.push(path)
  wrapper = mount(StatisticsView, {
    attachTo: document.body,
    global: { plugins: [router], provide: { [workspaceKey as symbol]: computed(() => workspace) } },
  })
  await flushPromises()
  return wrapper
}
const text = () => document.body.textContent!.replace(/\s+/g, ' ')
async function click(label: string | RegExp) {
  const button = [
    ...document.body.querySelectorAll<HTMLElement>('button, [role="menuitemradio"]'),
  ].find((b) => {
    const name = b.getAttribute('aria-label') ?? b.textContent!.trim()
    return typeof label === 'string' ? name === label : label.test(name)
  })
  if (!button) throw new Error(`No hay un botón «${String(label)}»`)
  button.click()
  await flushPromises()
}
async function pick(filter: string | RegExp, option: string) {
  const trigger = wrapper!
    .findAll('.filter-open')
    .find((b) => b.attributes('aria-label')!.match(filter))!
  await trigger.trigger('keydown', { key: 'Enter' })
  await flushPromises()
  await click(option)
}
const asked = () => mocks.getStatistics.mock.calls.map((call) => call[1])
const figures = () => wrapper!.findAll('.figure').map((f) => f.get('.visually-hidden').text())

beforeEach(() => {
  vi.useFakeTimers({ toFake: ['Date'], now: new Date(2026, 9, 10, 9) })
  setActivePinia(createPinia())
  vi.resetAllMocks()
  answer(usual)
  mocks.listAccounts.mockResolvedValue([account('cash', 'Efectivo'), account('bank', 'Banco')])
  mocks.listCategories.mockResolvedValue([])
  mocks.getCategoryNotes.mockResolvedValue({
    items: [
      { note: 'Alquiler', amount: 800000n, count: 1 },
      { note: 'Luz', amount: 150000n, count: 1 },
    ],
    unnamed: { amount: 50000n, count: 2 },
    rest: { amount: 0n, count: 0 },
    total: { amount: 1000000n, count: 4 },
  })
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
  vi.useRealTimers()
})

describe('Estadísticas', () => {
  it('opens on this month, day by day, against the same days of the previous one', async () => {
    await mountView()
    const ranges = asked().map((f) => `${f.from} ${f.to} ${f.granularity}`)
    expect(ranges).toHaveLength(4)
    expect(ranges).toEqual(
      expect.arrayContaining([
        '2026-10-01 2026-10-10 day',
        '2026-09-01 2026-09-10 month',
        '2026-09-01 2026-09-30 day',
        '2026-05-01 2026-10-10 month',
      ]),
    )
    expect(wrapper!.get('#period-title').text()).toBe('Octubre')
    expect(figures()).toEqual(['L 28,000.00', 'L 15,000.00', 'L 13,000.00'])
    expect(wrapper!.get('.stats-change').text().replace(/\s+/g, ' ')).toBe(
      'L 2,500.00 más que al 10 de septiembre',
    )
    expect(wrapper!.get('.stats-change strong').classes()).not.toContain('is-good')
  })

  it('switches everything to what came in', async () => {
    await mountView()
    await wrapper!.findAll('button.figure')[0]!.trigger('click')
    await flushPromises()
    expect(text()).toContain('Ingresos por mes')
    expect(wrapper!.get('.stats-change').text()).toContain('L 2,000.00 menos')
    expect(wrapper!.get('.ranking').text()).toContain('Salario')
    expect(router.currentRoute.value.query).toEqual({ kind: 'income' })
  })

  it('draws the pace against the whole previous month, and reads any day', async () => {
    await mountView()
    const plot = wrapper!.get('.pace-plot')
    expect(plot.attributes('aria-label')).toBe(
      'Gasto acumulado día a día, comparado con septiembre',
    )
    expect(wrapper!.findAll('.pace-plot path')).toHaveLength(2)
    await plot.trigger('keydown', { key: 'ArrowLeft' })
    expect(wrapper!.get('.pace-tip').text()).toContain('Día 10')
    expect(wrapper!.get('.pace-tip').text()).toContain('L 15,000.00')
    expect(wrapper!.get('.pace-tip').text()).toContain('L 20,000.00')
    await plot.trigger('keydown', { key: 'Escape' })
    expect(wrapper!.find('.pace-tip').exists()).toBe(false)
  })

  it('does not invent a comparison: nothing before, or it could not be read', async () => {
    answer((f) => (f.from === '2026-09-01' ? {} : usual(f)))
    await mountView()
    expect(wrapper!.get('.stats-change').text()).toBe(
      'Sin gastos al 10 de septiembre para comparar',
    )
    wrapper!.unmount()
    answer((f) => (f.from === '2026-09-01' ? new Error('Sin conexión') : usual(f)))
    await mountView()
    expect(figures()[1]).toBe('L 15,000.00')
    expect(wrapper!.get('.stats-change').text()).toBe('')
    expect(wrapper!.find('[role="alert"]').exists()).toBe(false)
  })

  it('moves with the bars, and the current one is always «this month»', async () => {
    await mountView()
    const names = wrapper!.findAll('.period-bar').map((b) => b.attributes('aria-label'))
    expect(names[0]).toBe('mayo: L 7,500.00')
    expect(names[5]).toBe('octubre: L 15,000.00')
    expect(wrapper!.get('[aria-label="Mes siguiente"]').attributes('disabled')).toBeDefined()
    mocks.getStatistics.mockClear()
    await click('Mes anterior')
    expect(wrapper!.get('#period-title').text()).toBe('Septiembre')
    expect(router.currentRoute.value.query).toEqual({ span: 'month', start: '2026-09-01' })
    // Las barras no se movieron: no se vuelven a pedir.
    expect(asked().some((f) => f.from === '2026-05-01')).toBe(false)
    await click(/^octubre/)
    expect(router.currentRoute.value.query).toEqual({})
  })

  it('can be read as a table', async () => {
    await mountView()
    await click('Ver como tabla')
    const rows = wrapper!.findAll('tbody tr')
    expect(rows).toHaveLength(6)
    expect(rows[5]!.text().replace(/\s+/g, ' ')).toContain('Octubre')
    expect(rows[5]!.findAll('td').map((td) => td.text())).toEqual([
      'L 28,000.00',
      'L 15,000.00',
      'L 13,000.00',
    ])
  })

  it('goes back to what is on screen when another period cannot be loaded, and retries', async () => {
    await mountView()
    answer(() => new Error('Sin conexión'))
    await click('Mes anterior')
    expect(wrapper!.get('[role="alert"]').text()).toContain('No pudimos cargar «Septiembre».')
    expect(wrapper!.get('#period-title').text()).toBe('Octubre')
    expect(wrapper!.get('.period-bar.is-selected').attributes('aria-label')).toContain('octubre')
    answer(usual)
    await click('Reintentar')
    expect(wrapper!.get('#period-title').text()).toBe('Septiembre')
    expect(wrapper!.find('[role="alert"]').exists()).toBe(false)
  })

  it('filters by dates and by account, and remembers both in the address', async () => {
    await mountView()
    await pick('Fechas', 'Últimos 30 días')
    expect(asked().some((f) => f.from === '2026-09-11' && f.to === '2026-10-10')).toBe(true)
    expect(wrapper!.find('.period-bars').exists()).toBe(false)
    await pick('Cuenta', 'Efectivo')
    expect(asked().slice(-1)[0]!.accountId).toBe('cash')
    expect(router.currentRoute.value.query).toEqual({ span: 'days30', accountId: 'cash' })
    // De una sola cuenta no hay reparto entre cuentas.
    expect(text()).not.toContain('Por cuenta')
    await click('Quitar fechas: Últimos 30 días')
    expect(wrapper!.get('#period-title').text()).toBe('Octubre')
  })

  it('starts from the address: another account, another period', async () => {
    await mountView('/dashboard/statistics?accountId=bank&span=year&start=2025-01-01')
    expect(asked()).toEqual(
      expect.arrayContaining([
        expect.objectContaining({ from: '2025-01-01', to: '2025-12-31', accountId: 'bank' }),
      ]),
    )
    expect(wrapper!.get('#period-title').text()).toBe('2025')
  })

  it('needs both ends for another range', async () => {
    await mountView()
    await pick('Fechas', 'Otro rango…')
    const [first, last] = document.body.querySelectorAll<HTMLInputElement>('input[type="date"]')
    const button = [...document.body.querySelectorAll<HTMLButtonElement>('.dialog button')].pop()!
    const set = async (input: HTMLInputElement, value: string) => {
      input.value = value
      input.dispatchEvent(new Event('input', { bubbles: true }))
      await flushPromises()
    }
    await set(first!, '2026-10-05')
    expect(button.disabled).toBe(true)
    await set(last!, '2026-10-01')
    expect(text()).toContain('La fecha inicial no puede ser posterior a la final.')
    await set(last!, '2026-10-08')
    document.body.querySelector('.range-dialog')!.dispatchEvent(new Event('submit'))
    await flushPromises()
    expect(wrapper!.get('#period-title').text()).toBe('5 oct – 8 oct')
    expect(asked().some((f) => f.from === '2026-10-01' && f.to === '2026-10-04')).toBe(true)
  })

  it('ranks the categories with their share and how much each changed', async () => {
    await mountView()
    const [home, food] = wrapper!.findAll('.ranked').map((r) => r.text().replace(/\s+/g, ' '))
    expect(home).toContain('L 10,000.00')
    expect(home).toContain('67 %')
    expect(home).toContain('L 860.00 menos')
    expect(food).toContain('33 %')
    expect(food).toContain('nuevo')
  })

  it('opens a category note by note, and from there its movements', async () => {
    await mountView()
    await wrapper!.findAll('button.ranked-row')[0]!.trigger('click')
    await flushPromises()
    expect(mocks.getCategoryNotes).toHaveBeenCalledWith(
      'ws',
      {
        from: '2026-10-01',
        to: '2026-10-10',
        kind: 'expense',
        categoryId: 'home',
        currency: 'HNL',
        accountId: undefined,
      },
      expect.anything(),
    )
    const rows = [...document.body.querySelectorAll('.notes-list > li')].map((r) =>
      r.textContent!.replace(/\s+/g, ' ').trim(),
    )
    expect(rows[0]).toContain('80.0 % · 1 vez')
    expect(rows[2]).toContain('Sin detalle')
    expect(rows[2]).toContain('5.0 % · 2 veces')
    await click('Ver los 2 movimientos')
    expect(router.currentRoute.value.path).toBe('/dashboard/transactions')
    expect(router.currentRoute.value.query).toEqual({
      kind: 'expense',
      categoryId: 'home',
      from: '2026-10-01',
      to: '2026-10-10',
    })
  })

  it('splits the period by account, archived ones too, and what is left over', async () => {
    mocks.listAccounts.mockResolvedValue([
      account('cash', 'Efectivo'),
      account('old', 'Vieja', { archived_at: '2026-10-02' }),
      account('usd', 'Dólares', { currency: 'USD' }),
    ])
    answer((f) =>
      f.accountId === 'cash'
        ? { totals: [money('900000', '0')] }
        : f.accountId === 'old'
          ? { totals: [money('450000', '0')] }
          : usual(f),
    )
    await mountView()
    await click('Por cuenta')
    const rows = wrapper!.findAll('.ranked').map((r) => r.text().replace(/\s+/g, ' '))
    expect(rows[0]).toContain('EfectivoL 9,000.0060 %')
    expect(rows[1]).toContain('Vieja (archivada)L 4,500.0030 %')
    expect(rows[2]).toContain('Otras cuentasL 1,500.0010 %')
    expect(asked().some((f) => f.accountId === 'usd')).toBe(false)
    const calls = asked().length
    await click('Por categoría')
    await click('Por cuenta')
    expect(asked()).toHaveLength(calls)
    await wrapper!.findAll('button.ranked-row')[0]!.trigger('click')
    await flushPromises()
    expect(router.currentRoute.value.query).toMatchObject({ kind: 'expense', accountId: 'cash' })
  })

  it('starts in the currency of the space, and offers the others', async () => {
    answer((f) => {
      const value = usual(f) as { totals: object[] }
      return { ...value, totals: [money('5000', '0', 'USD', 90), ...value.totals] }
    })
    await mountView()
    expect(figures()[1]).toBe('L 15,000.00')
    await wrapper!.get('input[name="stats-currency"][value="USD"]').setValue(true)
    expect(figures()[1]).toBe('$50.00')
  })

  it('hides every figure on request, and keeps the shape of the charts', async () => {
    await mountView()
    await click('Ocultar saldos')
    try {
      await wrapper!.get('.pace-plot').trigger('keydown', { key: 'ArrowLeft' })
      expect(wrapper!.html()).not.toMatch(/L\s\d[\d,]*\.\d\d/)
      expect(figures()).toEqual(['••••', '••••', '••••'])
      expect(wrapper!.findAll('.period-bar')).toHaveLength(6)
      expect(text()).toContain('67 %')
      await click('Ver como tabla')
      expect(wrapper!.html()).not.toMatch(/L\s\d[\d,]*\.\d\d/)
    } finally {
      await click('Mostrar saldos') // es global
    }
  })

  it('explains an empty period, a first failure and a lost session', async () => {
    answer(() => ({}))
    await mountView()
    expect(text()).toContain('No hay ingresos o gastos en este período.')
    wrapper!.unmount()
    answer(() => new Error('fetch failed'))
    await mountView()
    expect(wrapper!.get('[role="alert"]').text()).toContain('No pudimos cargar las estadísticas.')
    answer(usual)
    await click('Reintentar')
    expect(figures()[1]).toBe('L 15,000.00')
    answer(() => new ApiError('Tu sesión venció. Vuelve a entrar.', 401))
    useUiStore().notifyChanged()
    await flushPromises()
    expect(wrapper!.get('[role="alert"]').text()).toContain('Tu sesión venció.')
    expect(figures()[1]).toBe('L 15,000.00')
  })

  it('refreshes quietly when something changed elsewhere', async () => {
    await mountView()
    const calls = asked().length
    answer(() => new Error('Sin conexión'))
    useUiStore().notifyChanged()
    await flushPromises()
    expect(asked().length).toBe(calls + 4)
    expect(wrapper!.find('.stats-panel [role="alert"]').exists()).toBe(false)
    expect(text()).not.toContain('No pudimos actualizar')
    expect(figures()[1]).toBe('L 15,000.00')
  })
})
