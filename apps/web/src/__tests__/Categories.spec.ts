import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import CategoriesPanel from '../components/CategoriesPanel.vue'
import CategoryForm from '../components/CategoryForm.vue'
import CategoryIcon from '../components/CategoryIcon.vue'
import type { Category, NewCategory, CategoryChanges } from '../lib/categories'

const mocks = vi.hoisted(() => ({
  setCategoryArchived:
    vi.fn<
      (workspace: string, id: string, archived: boolean, signal?: AbortSignal) => Promise<Category>
    >(),
  listCategories: vi.fn<(workspace: string, signal?: AbortSignal) => Promise<Category[]>>(),
  createCategory:
    vi.fn<(workspace: string, data: NewCategory, signal?: AbortSignal) => Promise<Category>>(),
  updateCategory:
    vi.fn<
      (
        workspace: string,
        id: string,
        data: CategoryChanges,
        signal?: AbortSignal,
      ) => Promise<Category>
    >(),
}))
vi.mock('../lib/categories', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/categories')>()),
  ...mocks,
}))
const workspace = { id: 'workspace-test', name: 'Personal', base_currency: 'HNL', role: 'owner' }
const food: Category = {
  id: 'food',
  workspace_id: workspace.id,
  name: 'Comida',
  kind: 'expense',
  color: '#18864b',
  icon: 'utensils',
}

describe('categories', () => {
  it('archives and restores without exposing archived metadata editing', async () => {
    mocks.listCategories.mockResolvedValue([food])
    mocks.setCategoryArchived
      .mockResolvedValueOnce({ ...food, archived_at: '2026-10-09T12:00:00Z' })
      .mockResolvedValueOnce({ ...food, archived_at: null })
    const confirm = vi.spyOn(window, 'confirm').mockReturnValue(true)
    const wrapper = mount(CategoriesPanel, { props: { workspace } })
    await flushPromises()
    await wrapper.get('[aria-label="Archivar categoría Comida"]').trigger('click')
    await flushPromises()
    expect(wrapper.findAll('.account-card')).toHaveLength(0)
    await wrapper.get('.archive-filter select').setValue('archived')
    expect(wrapper.findAll('.account-card')).toHaveLength(1)
    expect(wrapper.find('[aria-label="Editar categoría Comida"]').exists()).toBe(false)
    await wrapper.get('[aria-label="Restaurar categoría Comida"]').trigger('click')
    await flushPromises()
    await wrapper.get('.archive-filter select').setValue('active')
    expect(wrapper.findAll('.account-card')).toHaveLength(1)
    confirm.mockRestore()
    wrapper.unmount()
  })
  beforeEach(() => {
    vi.resetAllMocks()
    mocks.listCategories.mockResolvedValue([])
  })
  it('lists and filters categories by income or expense', async () => {
    mocks.listCategories.mockResolvedValue([
      food,
      { ...food, id: 'salary', name: 'Salario', kind: 'income' },
    ])
    const wrapper = mount(CategoriesPanel, { props: { workspace } })
    await flushPromises()
    expect(wrapper.findAll('.category-card')).toHaveLength(2)
    await wrapper.findAll('.category-filters button')[1]!.trigger('click')
    expect(wrapper.findAll('.category-card')).toHaveLength(1)
    expect(wrapper.get('.category-card').text()).toContain('Comida')
    await wrapper.findAll('.category-filters button')[2]!.trigger('click')
    expect(wrapper.get('.category-card').text()).toContain('Salario')
  })
  it('chooses color and icon and retries with the same operation ID', async () => {
    mocks.createCategory
      .mockRejectedValueOnce(new Error('Network error'))
      .mockResolvedValueOnce(food)
    const wrapper = mount(CategoriesPanel, { props: { workspace } })
    await flushPromises()
    await wrapper.get('.section-heading button').trigger('click')
    await wrapper.get('[name="categoryName"]').setValue('Comida')
    await wrapper.get('[name="categoryColor"]').setValue('#18864b')
    await wrapper.get('button[aria-label="Icono Comida"]').trigger('click')
    expect(wrapper.get('button[aria-label="Icono Comida"]').attributes('aria-pressed')).toBe('true')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toContain('Network error')
    const first = mocks.createCategory.mock.calls[0]![1]
    expect(first).toMatchObject({
      name: 'Comida',
      kind: 'expense',
      icon: 'utensils',
      color: '#18864b',
    })
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(mocks.createCategory.mock.calls[1]![1].operationId).toBe(first.operationId)
    expect(wrapper.findAll('.category-card')).toHaveLength(1)
    expect(wrapper.find('form').exists()).toBe(false)
  })
  it('edits metadata without sending or exposing a type change', async () => {
    mocks.listCategories.mockResolvedValue([food])
    mocks.updateCategory.mockResolvedValue({ ...food, name: 'Alimentación' })
    const wrapper = mount(CategoriesPanel, { props: { workspace } })
    await flushPromises()
    await wrapper.get('button[aria-label="Editar categoría Comida"]').trigger('click')
    expect(wrapper.find('[name="categoryKind"]').exists()).toBe(false)
    await wrapper.get('[name="categoryName"]').setValue('Alimentación')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(mocks.updateCategory).toHaveBeenCalledWith(
      workspace.id,
      food.id,
      { name: 'Alimentación', color: '#18864b', icon: 'utensils' },
      expect.any(AbortSignal),
    )
  })
  it('keeps viewer access read-only', async () => {
    mocks.listCategories.mockResolvedValue([food])
    const wrapper = mount(CategoriesPanel, {
      props: { workspace: { ...workspace, role: 'viewer' } },
    })
    await flushPromises()
    expect(wrapper.find('.section-heading button').exists()).toBe(false)
    expect(wrapper.find('button[aria-label="Editar categoría Comida"]').exists()).toBe(false)
  })
  it('rejects blank names before emitting a save', async () => {
    const wrapper = mount(CategoryForm, { props: { category: null, busy: false } })
    await wrapper.get('[name="categoryName"]').setValue('   ')
    await wrapper.get('form').trigger('submit')
    expect(wrapper.emitted('save')).toBeUndefined()
    expect(wrapper.get('[role="alert"]').text()).toContain('Escribe un nombre')
  })
  it('uses safe fallbacks for legacy or unknown icons and colors', () => {
    const wrapper = mount(CategoryIcon, { props: { icon: '<svg>', color: 'url(external)' } })
    expect(wrapper.get('svg').attributes('style')).toContain('rgb(24, 134, 75)')
    expect(wrapper.get('svg').attributes('aria-hidden')).toBe('true')
  })
  it('does not resolve inherited object properties as icon components', () => {
    const wrapper = mount(CategoryIcon, { props: { icon: 'toString', color: '#18864b' } })
    expect(wrapper.find('svg').exists()).toBe(true)
  })
})
