import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { computed, defineComponent, h } from 'vue'
import { createMemoryHistory, createRouter } from 'vue-router'
import { ApiError } from '../lib/api'
import type { Category, CategoryChanges, NewCategory } from '../lib/categories'
import { categoryIconCatalog } from '../lib/categoryIcons'
import { categoryMonth, categoryNamed, iconChoices, needsIcon } from '../lib/categoryRules'
import type { CategoryNotes, CategoryTotal, Statistics } from '../lib/statistics'
import CategoriesView from '../modules/finance/categories/CategoriesView.vue'
import { workspaceKey } from '../modules/finance/workspace'
import ConfirmDialog from '../components/ui/ConfirmDialog.vue'
import ToastRegion from '../components/ui/ToastRegion.vue'
import { useToastStore } from '../stores/toasts'
import { useUiStore } from '../stores/ui'

const mocks = vi.hoisted(() => ({
  listCategories:
    vi.fn<(ws: string, signal?: AbortSignal, status?: string) => Promise<Category[]>>(),
  createCategory:
    vi.fn<(ws: string, data: NewCategory, signal?: AbortSignal) => Promise<Category>>(),
  updateCategory:
    vi.fn<
      (ws: string, id: string, data: CategoryChanges, signal?: AbortSignal) => Promise<Category>
    >(),
  setCategoryArchived:
    vi.fn<(ws: string, id: string, archived: boolean, signal?: AbortSignal) => Promise<Category>>(),
  getStatistics:
    vi.fn<(ws: string, filters: { from: string; to: string }) => Promise<Statistics>>(),
  getCategoryNotes: vi.fn<(ws: string, filters: object) => Promise<CategoryNotes>>(),
  listMovements: vi.fn<() => Promise<{ items: object[]; total: number }>>(),
  listAccounts: vi.fn<() => Promise<object[]>>(),
}))
vi.mock('../lib/categories', async (original) => ({
  ...(await original<typeof import('../lib/categories')>()),
  listCategories: mocks.listCategories,
  createCategory: mocks.createCategory,
  updateCategory: mocks.updateCategory,
  setCategoryArchived: mocks.setCategoryArchived,
}))
vi.mock('../lib/statistics', async (original) => ({
  ...(await original<typeof import('../lib/statistics')>()),
  getStatistics: mocks.getStatistics,
  getCategoryNotes: mocks.getCategoryNotes,
}))
vi.mock('../lib/transactions', async (original) => ({
  ...(await original<typeof import('../lib/transactions')>()),
  listMovements: mocks.listMovements,
}))
vi.mock('../lib/accounts', async (original) => ({
  ...(await original<typeof import('../lib/accounts')>()),
  listAccounts: mocks.listAccounts,
}))

const owner = { id: 'ws', name: 'Personal', base_currency: 'HNL', role: 'owner' }
const make = (id: string, name: string, extra: Partial<Category> = {}): Category => ({
  id,
  workspace_id: 'ws',
  name,
  kind: 'expense',
  color: '#1d7a50',
  icon: 'utensils',
  archived_at: null,
  ...extra,
})
const food = make('food', 'Comida')
const bus = make('bus', 'Bus', { icon: 'bus' })
const salary = make('pay', 'Salario', { kind: 'income', icon: 'briefcase-business' })
const old = '2026-10-09T12:00:00Z'

const row = (
  id: string | null,
  amount: bigint,
  count = 1,
  extra: Partial<CategoryTotal> = {},
): CategoryTotal => ({
  currency: 'HNL',
  kind: 'expense',
  id,
  name: id ?? 'Sin categoría',
  amount,
  count,
  ...extra,
})
const report = (categories: CategoryTotal[]): Statistics => {
  const sum = (kind: string) =>
    categories
      .filter((r) => r.kind === kind && r.currency === 'HNL')
      .reduce((all, r) => all + r.amount, 0n)
  const [income, expense] = [sum('income'), sum('expense')]
  return {
    timezone: 'America/Tegucigalpa',
    from: '2026-12-01',
    to: '2026-12-29',
    granularity: 'month',
    totals: [{ currency: 'HNL', income, expense, net: income - expense, count: 1 }],
    series: [],
    categories,
    previous: null,
  }
}
const now = [
  row('food', 120000n, 7),
  row('food', 1500n, 1, { currency: 'USD' }),
  row(null, 5000n, 2),
  row('pay', 3000000n, 1, { kind: 'income' }),
]

let wrapper: VueWrapper | undefined
let router: ReturnType<typeof createRouter>
async function mountView(workspace = owner, path = '/dashboard/categories') {
  router = createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/dashboard/categories/:id?', component: { template: '<div />' } },
      { path: '/dashboard/:rest(.*)', component: { template: '<div />' } },
    ],
  })
  await router.push(path)
  wrapper = mount(
    defineComponent({ setup: () => () => [h(CategoriesView), h(ConfirmDialog), h(ToastRegion)] }),
    {
      attachTo: document.body,
      global: {
        plugins: [router],
        provide: { [workspaceKey as symbol]: computed(() => workspace) },
      },
    },
  )
  await flushPromises()
}
const body = () => document.body
const text = () => (body().textContent ?? '').replace(/\s+/g, ' ')
const rows = () => [...body().querySelectorAll<HTMLElement>('.split-list .account-main')]
const names = () => rows().map((n) => n.querySelector('.movement-title')!.textContent)
const headings = () => [...body().querySelectorAll('.list-group h2')].map((n) => n.textContent)
const alert = () => body().querySelector('[role="alert"]')?.textContent ?? ''
const field = (selector: string) => body().querySelector<HTMLInputElement>(selector)!
const toasts = () => useToastStore().toasts.map((t) => t.message)
async function settle() {
  await flushPromises()
  await vi.dynamicImportSettled()
  await flushPromises()
}
const click = async (label: string | RegExp, scope: ParentNode = body()) => {
  const node = [...scope.querySelectorAll<HTMLElement>('button, a')].find((n) => {
    const found = n.textContent?.trim() ?? ''
    return typeof label === 'string' ? found === label : label.test(found)
  })
  if (!node) throw new Error(`No hay un botón «${String(label)}»`)
  node.click()
  await settle()
}
async function type(selector: string, value: string) {
  field(selector).value = value
  field(selector).dispatchEvent(new Event('input', { bubbles: true }))
  await flushPromises()
}
const pick = async (name: string, value: string) => {
  field(`input[name="${name}"][value="${value}"]`).click()
  await flushPromises()
}
const submit = async () => {
  body()
    .querySelector('.sheet form')!
    .dispatchEvent(new Event('submit', { cancelable: true }))
  await flushPromises()
}
const widen = () =>
  vi.stubGlobal('matchMedia', () => ({
    matches: true,
    addEventListener() {},
    removeEventListener() {},
  }))

beforeEach(() => {
  vi.useFakeTimers({ toFake: ['Date'], now: new Date(2026, 11, 29, 12) })
  vi.stubGlobal('scrollTo', () => {})
  localStorage.clear()
  setActivePinia(createPinia())
  vi.resetAllMocks()
  mocks.listCategories.mockResolvedValue([food, bus, salary])
  mocks.getStatistics.mockImplementation(async (_ws, { from }) =>
    report(from.startsWith('2026-12') ? now : [row('food', 89000n)]),
  )
  mocks.getCategoryNotes.mockResolvedValue({
    total: { amount: 120000n, count: 7 },
    items: [{ note: 'Pulpería', amount: 90000n, count: 5 }],
    rest: { amount: 0n, count: 0 },
    unnamed: { amount: 30000n, count: 2 },
  } as CategoryNotes)
  mocks.listMovements.mockResolvedValue({ items: [], total: 0 })
  mocks.listAccounts.mockResolvedValue([])
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
  vi.unstubAllGlobals()
  vi.useRealTimers()
})

describe('Reglas de las categorías', () => {
  it('finds one with the same name without counting case or accents, an open one first', () => {
    const list = [
      make('a', 'Educación', { archived_at: old }),
      make('b', 'educacion'),
      make('c', 'Educación', { kind: 'income' }),
    ]
    expect(categoryNamed(' EDUCACIÓN ', 'expense', list)?.id).toBe('b')
    expect(categoryNamed('Educación', 'expense', list, 'b')?.id).toBe('a')
    expect(categoryNamed('  ', 'expense', list)).toBeUndefined()
  })

  it('counts no icon, the generic one and an unknown one as missing', () => {
    expect([null, 'tag', 'de-otra-version', 'car'].map((icon) => needsIcon({ icon }))).toEqual([
      true,
      true,
      true,
      false,
    ])
  })

  it('keeps the space currency big, and another one if it was not used', () => {
    const month = categoryMonth(report(now), 'HNL')
    expect(month.of('food', 'expense').map((r) => r.currency)).toEqual(['HNL', 'USD'])
    expect([month.total('expense'), month.amount('food', 'expense')]).toEqual([125000n, 120000n])
    expect(categoryMonth(report(now), 'EUR').currency).toBe('HNL')
  })

  it('offers six icons: the chosen one, its group, and the common ones', () => {
    expect(iconChoices('tag', 'income')[0]).toBe('briefcase-business')
    const near = iconChoices('car', 'expense')
    expect(near[0]).toBe('car')
    expect(near).toHaveLength(6)
    expect(new Set(near).size).toBe(6)
  })
})

describe('Categorías', () => {
  it('shows what each one took this month, the biggest first, and the rest apart', async () => {
    await mountView()
    expect(headings()).toEqual(['En diciembre', 'Sin usar en diciembre'])
    expect(names()).toEqual(['Comida', 'Sin categoría', 'Bus'])
    expect(rows()[0]!.textContent).toMatch(/7 movimientos|8 movimientos/)
    expect(rows()[0]!.textContent).toMatch(/más (\$|USD)\s?15\.00/)
    expect(rows()[0]!.querySelector('.movement-amount')!.textContent).toMatch(/L\s1,200\.00/)
    // Lo que no tiene categoría cuenta, pero no hay nada que abrir.
    expect(rows()[1]!.tagName).toBe('DIV')
    expect(text()).toMatch(/Gastos L\s1,250\.00/)
    await pick('category-filter', 'income')
    expect(names()).toEqual(['Salario'])
  })

  it('still works without the month figures, says so, and retries', async () => {
    mocks.getStatistics.mockRejectedValue(new Error('x'))
    await mountView()
    expect(names()).toEqual(['Bus', 'Comida'])
    expect(alert()).toContain('No pudimos cargar lo de este mes.')
    mocks.getStatistics.mockResolvedValue(report(now))
    await click('Reintentar')
    expect(names()).toEqual(['Comida', 'Sin categoría', 'Bus'])
  })

  it('hides every amount when the balances are hidden', async () => {
    localStorage.setItem('pisto.hideBalances', '1')
    await mountView(owner, '/dashboard/categories')
    if (!text().includes('••••'))
      body().querySelector<HTMLElement>('[aria-label="Ocultar saldos"]')!.click()
    await flushPromises()
    expect(rows()[0]!.textContent).not.toMatch(/\d\.00/)
    expect(text()).toContain('Gastos ••••')
    body().querySelector<HTMLElement>('[aria-label="Mostrar saldos"]')!.click()
    await flushPromises()
  })

  it('guides a space without categories to create the first one', async () => {
    mocks.listCategories.mockResolvedValue([])
    await mountView()
    expect(text()).toContain('Aún no tienes categorías')
    await click('Crear mi primera categoría')
    expect(body().querySelector('.sheet-title')!.textContent).toBe('Nueva categoría')
  })

  it('searches both kinds and the archived ones, and offers to create what is missing', async () => {
    mocks.listCategories.mockResolvedValue([
      ...['Agua', 'Luz', 'Gas', 'Café', 'Ropa', 'Cine'].map((name) => make(name, name)),
      make('g1', 'Caja chica', { archived_at: old }),
      salary,
      make('g2', 'Caja de ahorro', { kind: 'income' }),
    ])
    await mountView()
    await type('#category-search', 'CAJA')
    expect(headings()).toEqual(['Ingresos', 'Archivadas'])
    await type('#category-search', 'cafe')
    expect(names()).toEqual(['Café'])
    await type('#category-search', 'mascota')
    expect(text()).toContain('No hay ninguna con «mascota»')
    await click('Crear «Mascota»')
    expect(field('#category-name').value).toBe('Mascota')
    // Con el nombre puesto, su icono ya se propone.
    expect(field('input[name="category-icon"]:checked').value).toBe('paw-print')
  })

  it('opens one with how it compares, what it went on and its latest movements', async () => {
    mocks.listMovements.mockResolvedValue({
      items: [
        {
          id: 'm1',
          kind: 'expense',
          category_id: 'food',
          category_name: 'Comida',
          occurred_at: '2026-12-20T18:00:00Z',
          note: 'Pulpería',
          deleted_at: null,
          entries: [
            { account_id: 'a', account_name: 'Caja', currency: 'HNL', amount_minor: '-900' },
          ],
        },
      ],
      total: 9,
    })
    await mountView()
    rows()[0]!.click()
    await settle()
    expect(router.currentRoute.value.path).toBe('/dashboard/categories/food')
    expect(body().querySelector('h1')!.textContent).toBe('Comida')
    expect(text()).toContain('Categoría de gastos')
    expect(text()).toContain('En diciembre · 8 movimientos')
    expect(text()).toMatch(/L\s310\.00 más que al 29 de noviembre/)
    expect(text()).toContain('En qué')
    expect(text()).toContain('Pulpería')
    expect(mocks.getCategoryNotes.mock.calls[0]![1]).toMatchObject({
      from: '2026-12-01',
      to: '2026-12-29',
      categoryId: 'food',
      currency: 'HNL',
    })
    const all = [...body().querySelectorAll('a')].find((a) => /Ver los 9/.test(a.textContent!))!
    expect(all.getAttribute('href')).toBe('/dashboard/transactions?kind=expense&categoryId=food')
  })

  it('puts it beside the list when there is room, and lets go of it when switching kind', async () => {
    widen()
    await mountView()
    expect(body().querySelector('.split-panel h2')!.textContent).toBe('Comida')
    rows()[2]!.click()
    await settle()
    expect(body().querySelector('.split-panel h2')!.textContent).toBe('Bus')
    await pick('category-filter', 'income')
    await settle()
    expect(body().querySelector('.split-panel h2')!.textContent).toBe('Salario')
    expect(router.currentRoute.value.path).toBe('/dashboard/categories')
  })

  it('goes back to the list when the address names one that does not exist', async () => {
    await mountView(owner, '/dashboard/categories/nope')
    await settle()
    expect(router.currentRoute.value.path).toBe('/dashboard/categories')
  })

  it('proposes an icon from the name until one is chosen by hand', async () => {
    mocks.createCategory.mockImplementation(async (_ws, data) => {
      const created = make('new', data.name, { icon: data.icon, color: data.color })
      mocks.listCategories.mockResolvedValue([food, bus, salary, created])
      return created
    })
    await mountView()
    await click('Nueva categoría')
    await type('#category-name', 'Gasolina')
    const proposed = field('input[name="category-icon"]:checked').value
    expect(proposed).not.toBe('tag')
    await pick('category-color', '#1d7a50')
    await type('#category-name', 'Netflix')
    expect(field('input[name="category-icon"]:checked').value).toBe(proposed)
    await submit()
    await settle()
    expect(mocks.createCategory.mock.calls[0]![1]).toMatchObject({
      name: 'Netflix',
      kind: 'expense',
      icon: proposed,
      color: '#1d7a50',
    })
    expect(toasts()).toContain('Categoría creada.')
    expect(useUiStore().dataVersion).toBe(1)
    expect(router.currentRoute.value.path).toBe('/dashboard/categories/new')
  })

  it('has the whole catalog behind «Más iconos», with a search', async () => {
    await mountView()
    await click('Nueva categoría')
    expect(body().querySelectorAll('input[name="category-icon"]')).toHaveLength(6)
    await click('Más iconos')
    await vi.waitFor(() =>
      expect(body().querySelectorAll('input[name="category-icon"]')).toHaveLength(
        categoryIconCatalog.length,
      ),
    )
    await type('#category-icon-search', 'CAFÉ')
    expect(field('input[name="category-icon"][aria-label="Café"]')).not.toBeNull()
    await type('#category-icon-search', 'zzzz')
    expect(text()).toContain('No hay iconos para «zzzz».')
  })

  it('without an answer only repeats the same attempt, and does not duplicate it', async () => {
    mocks.createCategory
      .mockRejectedValueOnce(new Error('Network error'))
      .mockRejectedValueOnce(new ApiError('Tu sesión caducó.', 401))
      .mockResolvedValueOnce(make('new', 'Cine'))
    await mountView()
    await click('Nueva categoría')
    await type('#category-name', 'Cine')
    await submit()
    expect(alert()).toContain('No sabemos si llegó a crearse.')
    expect(field('#category-name').disabled).toBe(true)
    // Que ahora diga que no, no aclara la primera vez.
    await submit()
    expect(alert()).toContain('Tu sesión caducó.')
    expect(field('#category-name').disabled).toBe(true)
    await submit()
    await settle()
    const ids = mocks.createCategory.mock.calls.map((call) => call[1].operationId)
    expect(new Set(ids).size).toBe(1)
    expect(toasts()).toContain('Categoría creada.')
  })

  it('lets a rejected creation be corrected', async () => {
    mocks.createCategory.mockRejectedValueOnce(new ApiError('Ese nombre no vale.', 400))
    await mountView()
    await click('Nueva categoría')
    await type('#category-name', 'x')
    await submit()
    expect(alert()).toContain('Ese nombre no vale.')
    expect(field('#category-name').disabled).toBe(false)
  })

  it('warns about a twin, and brings back the archived one instead of another', async () => {
    const gym = make('gym', 'Gimnasio', { archived_at: old })
    mocks.listCategories.mockResolvedValue([food, gym])
    mocks.setCategoryArchived.mockResolvedValue({ ...gym, archived_at: null })
    await mountView()
    await click('Nueva categoría')
    await type('#category-name', 'comida')
    expect(text()).toContain('Ya tienes «Comida». Si la creas, habrá dos iguales.')
    await type('#category-name', 'gimnasio')
    expect(text()).toContain('Ya tienes «Gimnasio», archivada.')
    await click('Restaurar')
    expect(mocks.setCategoryArchived).toHaveBeenCalledWith('ws', 'gym', false, expect.anything())
    expect(mocks.createCategory).not.toHaveBeenCalled()
    expect(router.currentRoute.value.path).toBe('/dashboard/categories/gym')
  })

  it('edits name, colour and icon, but not the type; without changes it just closes', async () => {
    mocks.updateCategory.mockResolvedValue({ ...food, name: 'Alimentación' })
    await mountView(owner, '/dashboard/categories/food')
    await click('Editar')
    expect(body().querySelector('input[name="category-kind"]')).toBeNull()
    expect(text()).toContain('El tipo no se puede cambiar.')
    await submit()
    expect(mocks.updateCategory).not.toHaveBeenCalled()
    await click('Editar')
    await type('#category-name', 'Alimentación')
    // Ya tiene icono: el nombre no lo cambia.
    await submit()
    expect(mocks.updateCategory).toHaveBeenCalledWith(
      'ws',
      'food',
      { name: 'Alimentación', color: '#1d7a50', icon: 'utensils' },
      expect.anything(),
    )
    expect(toasts()).toContain('Categoría guardada.')
  })

  it('keeps a colour that is not in the palette (an older category)', async () => {
    mocks.listCategories.mockResolvedValue([{ ...food, color: '#18864b' }])
    mocks.updateCategory.mockResolvedValue(food)
    await mountView(owner, '/dashboard/categories/food')
    await click('Editar')
    expect(field('input[name="category-color"]:checked').value).toBe('#18864b')
    await type('#category-name', 'Otra')
    await submit()
    expect(mocks.updateCategory.mock.calls[0]![2].color).toBe('#18864b')
  })

  it('rejects a blank name, and asks before losing what was typed', async () => {
    await mountView()
    await click('Nueva categoría')
    await type('#category-name', '   ')
    await submit()
    expect(mocks.createCategory).not.toHaveBeenCalled()
    expect(body().querySelector('#category-name-error')).not.toBeNull()
    await type('#category-name', 'Cine')
    await click('Cancelar')
    expect(text()).toContain('La categoría aún no se ha creado.')
    await click('Seguir aquí')
    expect(field('#category-name').value).toBe('Cine')
    await click('Cancelar')
    await click('Descartar')
    expect(body().querySelector('#category-name')).toBeNull()
  })

  it('archives without asking, with an undo', async () => {
    const gone = { ...food, archived_at: old }
    mocks.setCategoryArchived.mockResolvedValueOnce(gone).mockResolvedValueOnce(food)
    await mountView(owner, '/dashboard/categories/food')
    mocks.listCategories.mockResolvedValue([gone, bus, salary])
    await click('Archivar categoría')
    expect(mocks.setCategoryArchived).toHaveBeenCalledWith('ws', 'food', true, expect.anything())
    expect(toasts()).toContain('«Comida» archivada.')
    expect(text()).toContain('Restaurar categoría')
    mocks.listCategories.mockResolvedValue([food, bus, salary])
    await click('Deshacer')
    expect(mocks.setCategoryArchived).toHaveBeenLastCalledWith(
      'ws',
      'food',
      false,
      expect.anything(),
    )
    expect(text()).not.toContain('Restaurar categoría')
  })

  it('folds the archived ones, and opens them if there is nothing else', async () => {
    const folded = () => !body().querySelector('.fold')!.classList.contains('is-open')
    mocks.listCategories.mockResolvedValue([food, { ...bus, archived_at: old }])
    await mountView()
    expect(folded()).toBe(true)
    await click('1 archivada')
    expect(folded()).toBe(false)
    wrapper!.unmount()
    mocks.listCategories.mockResolvedValue([{ ...bus, archived_at: old }])
    await mountView()
    expect(text()).toContain('Las que tienes están archivadas.')
    expect(folded()).toBe(false)
  })

  it('organizes the ones without an icon: proposes, applies, and retries the failures', async () => {
    const plain = [
      make('v', 'Streaming', { icon: 'tag', color: null }),
      make('z', 'Zeta', { icon: null, color: null }),
    ]
    mocks.listCategories.mockResolvedValue([food, ...plain])
    mocks.updateCategory
      .mockRejectedValueOnce(new Error('x'))
      .mockImplementation(async (_ws, id, data) => make(id, data.name, data))
    await mountView()
    // Sin icono se reconocen por su inicial.
    expect(
      rows()
        .find((n) => /Zeta/.test(n.textContent!))!
        .querySelector('.category-dot b')!.textContent,
    ).toBe('Z')
    await click(/2 categorías sin icono propio/)
    expect(text()).toContain('Con propuesta (1)')
    expect(text()).toContain('Sin propuesta (1)')
    await click('Aplicar 1 cambio')
    expect(alert()).toContain('1 categoría no se pudo actualizar.')
    await click(/No pudimos guardarla/)
    expect(mocks.updateCategory).toHaveBeenCalledTimes(2)
    expect(mocks.updateCategory.mock.calls[1]![2].icon).not.toBe('tag')
    expect(toasts()).toContain('Se actualizó 1 categoría.')
    expect(text()).toContain('1 categoría sin icono propio')
  })

  it('leaves them as they are and does not insist', async () => {
    mocks.listCategories.mockResolvedValue([food, make('z', 'Zeta', { icon: null })])
    await mountView()
    await click('Dejarla así')
    expect(text()).not.toContain('sin icono propio')
    wrapper!.unmount()
    await mountView()
    expect(text()).not.toContain('sin icono propio')
  })

  it('keeps viewer access read-only', async () => {
    mocks.listCategories.mockResolvedValue([food, make('z', 'Zeta', { icon: null })])
    await mountView({ ...owner, role: 'viewer' })
    expect(text()).toContain('Solo lectura')
    expect(text()).not.toContain('Nueva categoría')
    expect(text()).not.toContain('sin icono propio')
    rows()[0]!.click()
    await settle()
    expect(text()).not.toContain('Editar')
    expect(text()).not.toContain('Archivar categoría')
  })

  it('reports a failure to load, with a retry', async () => {
    mocks.listCategories.mockRejectedValueOnce(new Error('Tu sesión no es válida.'))
    await mountView()
    expect(alert()).toContain('Tu sesión no es válida.')
    await click('Reintentar')
    expect(names()).toEqual(['Comida', 'Sin categoría', 'Bus'])
  })
})
