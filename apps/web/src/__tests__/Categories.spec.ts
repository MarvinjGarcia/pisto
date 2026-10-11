import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { computed, defineComponent, h } from 'vue'
import type { Category, CategoryChanges, NewCategory } from '../lib/categories'
import { categoryIconCatalog } from '../lib/categoryIcons'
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
}))
vi.mock('../lib/categories', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/categories')>()),
  ...mocks,
}))

const owner = { id: 'ws', name: 'Personal', base_currency: 'HNL', role: 'owner' }
const food: Category = {
  id: 'food',
  workspace_id: 'ws',
  name: 'Comida',
  kind: 'expense',
  color: '#1d7a50',
  icon: 'utensils',
  archived_at: null,
}
const salary: Category = {
  ...food,
  id: 'pay',
  name: 'Salario',
  kind: 'income',
  icon: 'briefcase-business',
}

let wrapper: VueWrapper | undefined
async function mountView(workspace = owner) {
  wrapper = mount(
    defineComponent({ setup: () => () => [h(CategoriesView), h(ConfirmDialog), h(ToastRegion)] }),
    {
      attachTo: document.body,
      global: { provide: { [workspaceKey as symbol]: computed(() => workspace) } },
    },
  )
  await flushPromises()
  return wrapper
}
const body = () => document.body
const text = () => body().textContent ?? ''
const click = async (label: string | RegExp, scope: ParentNode = body()) => {
  const node = [...scope.querySelectorAll<HTMLElement>('button, a, [role="menuitem"]')].find((n) =>
    typeof label === 'string' ? n.textContent?.trim() === label : label.test(n.textContent ?? ''),
  )
  if (!node) throw new Error(`No hay un botón «${String(label)}»`)
  node.click()
  await flushPromises()
}
async function type(selector: string, value: string) {
  const input = body().querySelector<HTMLInputElement>(selector)!
  input.value = value
  input.dispatchEvent(new Event('input', { bubbles: true }))
  await flushPromises()
}
const radio = async (name: string, label: string) => {
  const input = body().querySelector<HTMLInputElement>(
    `input[name="${name}"][aria-label="${label}"]`,
  )!
  input.click()
  await flushPromises()
}
const submit = async () => {
  body()
    .querySelector('.sheet form')!
    .dispatchEvent(new Event('submit', { cancelable: true }))
  await flushPromises()
}
async function openMenu(name: string) {
  const trigger = body().querySelector<HTMLElement>(`[aria-label="Acciones de ${name}"]`)!
  trigger.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true }))
  await flushPromises()
}

beforeEach(() => {
  setActivePinia(createPinia())
  vi.clearAllMocks()
  mocks.listCategories.mockResolvedValue([food, salary])
  mocks.createCategory.mockResolvedValue(food)
  mocks.updateCategory.mockResolvedValue({ ...food, name: 'Alimentación' })
  mocks.setCategoryArchived.mockResolvedValue({ ...food, archived_at: '2026-10-09T12:00:00Z' })
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
})

describe('Categorías', () => {
  it('shows the expenses first, and switches to the incomes', async () => {
    await mountView()
    expect(
      [...body().querySelectorAll('.category-tile .movement-title')].map((n) => n.textContent),
    ).toEqual(['Comida'])
    body().querySelector<HTMLInputElement>('input[name="category-filter"][value="income"]')!.click()
    await flushPromises()
    expect(
      [...body().querySelectorAll('.category-tile .movement-title')].map((n) => n.textContent),
    ).toEqual(['Salario'])
  })

  it('guides a space without categories to create the first one', async () => {
    mocks.listCategories.mockResolvedValue([])
    await mountView()
    expect(text()).toContain('Crea tu primera categoría')
    await click('Crear mi primera categoría')
    expect(body().querySelector('.sheet-title')!.textContent).toBe('Nueva categoría')
  })

  it('creates a category choosing a named colour and an icon, and retries with the same operation ID', async () => {
    mocks.createCategory
      .mockRejectedValueOnce(new Error('Network error'))
      .mockResolvedValueOnce(food)
    await mountView()
    await click('Nueva categoría')
    await type('#category-name', 'Comida')
    await radio('category-color', 'Verde')
    await radio('category-icon', 'Comida')
    expect(body().querySelector('.swatches legend')!.textContent).toContain('Verde')
    await submit()
    expect(body().querySelector('[role="alert"]')!.textContent).toContain('Network error')
    const first = mocks.createCategory.mock.calls[0]![1]
    expect(first).toMatchObject({
      name: 'Comida',
      kind: 'expense',
      icon: 'utensils',
      color: '#1d7a50',
    })
    await submit()
    expect(mocks.createCategory.mock.calls[1]![1].operationId).toBe(first.operationId)
    expect(body().querySelector('.sheet')).toBeNull()
    expect(useToastStore().toasts.map((t) => t.message)).toContain('Categoría creada.')
    expect(useUiStore().dataVersion).toBe(1)
  })

  it('offers the whole icon catalog, grouped, and a search that ignores accents and case', async () => {
    await mountView()
    await click('Nueva categoría')
    expect(body().querySelectorAll('input[name="category-icon"]')).toHaveLength(
      categoryIconCatalog.length,
    )
    expect(body().querySelectorAll('.icon-group').length).toBeGreaterThanOrEqual(8)
    await type('#icon-search', 'CAFÉ')
    const names = [...body().querySelectorAll('input[name="category-icon"]')].map((n) =>
      n.getAttribute('aria-label'),
    )
    expect(names).toContain('Café')
    expect(names.length).toBeLessThan(8)
    expect(body().querySelectorAll('.icon-group')).toHaveLength(0)
    await type('#icon-search', 'zzzz')
    expect(text()).toContain('No hay iconos para «zzzz».')
  })

  it('starts a new category with the kind that is being viewed', async () => {
    await mountView()
    body().querySelector<HTMLInputElement>('input[name="category-filter"][value="income"]')!.click()
    await flushPromises()
    await click('Nueva categoría')
    await type('#category-name', 'Bono')
    await submit()
    expect(mocks.createCategory.mock.calls[0]![1]).toMatchObject({ kind: 'income' })
  })

  it('edits name, colour and icon without exposing a type change', async () => {
    await mountView()
    body().querySelector<HTMLElement>('button.tile-main')!.click()
    await flushPromises()
    expect(body().querySelector('.sheet-title')!.textContent).toBe('Editar categoría')
    expect(body().querySelector('input[name="category-kind"]')).toBeNull()
    expect(text()).toContain('No se cambia para proteger el historial')
    await type('#category-name', 'Alimentación')
    await submit()
    expect(mocks.updateCategory).toHaveBeenCalledWith(
      'ws',
      'food',
      { name: 'Alimentación', color: '#1d7a50', icon: 'utensils' },
      expect.anything(),
    )
    expect(text()).toContain('Categoría actualizada.')
  })

  it('keeps a colour that is not in the palette (an older category) as one more option', async () => {
    mocks.listCategories.mockResolvedValue([{ ...food, color: '#18864b' }])
    await mountView()
    body().querySelector<HTMLElement>('button.tile-main')!.click()
    await flushPromises()
    expect(body().querySelector('.swatches legend')!.textContent).toContain('#18864b')
    expect(body().querySelector('input[aria-label="Actual"]')).not.toBeNull()
    await submit()
    expect(mocks.updateCategory.mock.calls[0]![2].color).toBe('#18864b')
  })

  it('rejects a blank name before asking the server', async () => {
    await mountView()
    await click('Nueva categoría')
    await type('#category-name', '   ')
    await submit()
    expect(mocks.createCategory).not.toHaveBeenCalled()
    expect(body().querySelector('#category-name-error')!.textContent).toBe(
      'Escribe un nombre para la categoría.',
    )
  })

  it('asks before archiving, offers to undo, and restores from the archived list', async () => {
    mocks.setCategoryArchived
      .mockResolvedValueOnce({ ...food, archived_at: '2026-10-09T12:00:00Z' })
      .mockResolvedValueOnce(food)
    await mountView()
    await openMenu('Comida')
    await click('Archivar')
    expect(text()).toContain('¿Archivar «Comida»?')
    await click('Volver')
    expect(mocks.setCategoryArchived).not.toHaveBeenCalled()
    await openMenu('Comida')
    await click('Archivar')
    // El servidor ya lo tiene archivado cuando la pantalla se actualiza en segundo plano.
    mocks.listCategories.mockResolvedValue([
      { ...food, archived_at: '2026-10-09T12:00:00Z' },
      salary,
    ])
    await click('Archivar', body().querySelector('[role="alertdialog"]') as HTMLElement)
    expect(mocks.setCategoryArchived).toHaveBeenCalledWith('ws', 'food', true, expect.anything())
    expect(body().querySelectorAll('.category-tile')).toHaveLength(0)
    expect(text()).toContain('Categoría archivada.')
    mocks.listCategories.mockResolvedValue([food, salary])
    await click('Deshacer')
    expect(mocks.setCategoryArchived).toHaveBeenLastCalledWith(
      'ws',
      'food',
      false,
      expect.anything(),
    )
    expect(body().querySelectorAll('.category-tile')).toHaveLength(1)
  })

  it('shows archived categories apart and only lets them be restored', async () => {
    mocks.listCategories.mockResolvedValue([{ ...food, archived_at: '2026-10-09T12:00:00Z' }])
    await mountView()
    expect(text()).toContain('Aún no tienes categorías de gasto')
    await click(/Archivadas · 1/)
    expect(body().querySelector('.category-tile .movement-sub')!.textContent).toBe('Archivada')
    expect(body().querySelector('button.tile-main')).toBeNull()
    await openMenu('Comida')
    expect(
      [...body().querySelectorAll('[role="menuitem"]')].map((n) => n.textContent?.trim()),
    ).toEqual(['Restaurar'])
  })

  it('keeps viewer access read-only', async () => {
    await mountView({ ...owner, role: 'viewer' })
    expect(text()).not.toContain('Nueva categoría')
    expect(body().querySelector('[aria-label="Acciones de Comida"]')).toBeNull()
    expect(body().querySelector('button.tile-main')).toBeNull()
    expect(text()).toContain('Tienes acceso de lectura')
  })

  it('reports a failure to load, with a retry', async () => {
    mocks.listCategories.mockRejectedValueOnce(new Error('Tu sesión no es válida.'))
    await mountView()
    expect(body().querySelector('[role="alert"]')!.textContent).toContain('Tu sesión no es válida.')
    await click('Reintentar')
    expect(body().querySelectorAll('.category-tile')).toHaveLength(1)
  })
})
