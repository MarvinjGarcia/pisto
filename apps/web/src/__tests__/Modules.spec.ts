import { describe, expect, it, vi } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import { createMemoryHistory, createRouter } from 'vue-router'
import WorkspaceLayout from '../layouts/WorkspaceLayout.vue'
import AccountsView from '../modules/finance/accounts/AccountsView.vue'
import CategoriesView from '../modules/finance/categories/CategoriesView.vue'
import TransactionsView from '../modules/finance/transactions/TransactionsView.vue'
vi.mock('../lib/api', () => ({
  getIdentity: async () => ({
    workspaces: [
      { id: 'one', name: 'Personal', base_currency: 'HNL', role: 'owner' },
      { id: 'two', name: 'Otro', base_currency: 'USD', role: 'viewer' },
    ],
  }),
}))
vi.mock('../components/AccountsPanel.vue', () => ({
  default: {
    props: ['workspace'],
    template: '<div data-testid="accounts">{{ workspace.id }}</div>',
  },
}))
vi.mock('../components/CategoriesPanel.vue', () => ({
  default: {
    props: ['workspace'],
    template: '<div data-testid="categories">{{ workspace.id }}</div>',
  },
}))
vi.mock('../components/TransactionsPanel.vue', () => ({
  default: {
    props: ['workspace'],
    template: '<div data-testid="transactions">{{ workspace.id }}</div>',
  },
}))
describe('financial module navigation', () => {
  it('renders only the active module, preserves selection and applies it on navigation', async () => {
    const router = createRouter({
      history: createMemoryHistory(),
      routes: [
        {
          path: '/dashboard',
          component: WorkspaceLayout,
          children: [
            { path: 'accounts', component: AccountsView },
            { path: 'categories', component: CategoriesView },
            { path: 'transactions', component: TransactionsView },
          ],
        },
      ],
    })
    await router.push('/dashboard/accounts')
    await router.isReady()
    const wrapper = mount({ template: '<RouterView />' }, { global: { plugins: [router] } })
    await flushPromises()
    expect(wrapper.find('[data-testid="accounts"]').text()).toBe('one')
    expect(wrapper.find('[data-testid="categories"]').exists()).toBe(false)
    await wrapper.get('select').setValue('two')
    await flushPromises()
    expect(wrapper.find('[data-testid="accounts"]').text()).toBe('two')
    await router.push('/dashboard/categories')
    await flushPromises()
    expect(wrapper.find('[data-testid="accounts"]').exists()).toBe(false)
    expect(wrapper.find('[data-testid="categories"]').text()).toBe('two')
    await router.push('/dashboard/transactions')
    await flushPromises()
    expect(wrapper.find('[data-testid="categories"]').exists()).toBe(false)
    expect(wrapper.find('[data-testid="transactions"]').text()).toBe('two')
    wrapper.unmount()
  })
})
