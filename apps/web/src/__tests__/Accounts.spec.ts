import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import AccountsPanel from '../components/AccountsPanel.vue'
import AccountForm from '../components/AccountForm.vue'
import type { Account, NewAccount, AccountChanges } from '../lib/accounts'

const mocks = vi.hoisted(() => ({
  listAccounts: vi.fn<(workspace: string, signal?: AbortSignal) => Promise<Account[]>>(),
  createAccount:
    vi.fn<(workspace: string, data: NewAccount, signal?: AbortSignal) => Promise<Account>>(),
  updateAccount:
    vi.fn<
      (
        workspace: string,
        id: string,
        data: AccountChanges,
        signal?: AbortSignal,
      ) => Promise<Account>
    >(),
}))
vi.mock('../lib/accounts', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/accounts')>()),
  ...mocks,
}))
const workspace = { id: 'workspace-test', name: 'Personal', base_currency: 'HNL', role: 'owner' }
const cash: Account = {
  id: 'cash-test',
  workspace_id: workspace.id,
  name: 'Efectivo',
  kind: 'cash',
  currency: 'HNL',
  include_in_total: true,
  balance_minor: '12345',
}

describe('accounts', () => {
  beforeEach(() => {
    vi.resetAllMocks()
    mocks.listAccounts.mockResolvedValue([])
  })
  it('lists accounts and keeps different currencies separate in totals', async () => {
    mocks.listAccounts.mockResolvedValue([
      cash,
      { ...cash, id: 'usd', currency: 'USD', balance_minor: '-50000' },
      { ...cash, id: 'excluded', include_in_total: false, balance_minor: '99999' },
    ])
    const wrapper = mount(AccountsPanel, { props: { workspace } })
    await flushPromises()
    expect(wrapper.findAll('.account-card')).toHaveLength(3)
    expect(wrapper.get('.account-totals').text()).toContain('123.45 HNL')
    expect(wrapper.get('.account-totals').text()).toContain('-500.00 USD')
  })
  it('creates an account and retries with the same operation ID after a network error', async () => {
    mocks.createAccount
      .mockRejectedValueOnce(new Error('Network error'))
      .mockResolvedValueOnce(cash)
    const wrapper = mount(AccountsPanel, { props: { workspace } })
    await flushPromises()
    await wrapper.get('.section-heading button').trigger('click')
    await wrapper.get('[name="accountName"]').setValue('Efectivo')
    await wrapper.get('[name="openingBalance"]').setValue('123.45')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toContain('Network error')
    const first = mocks.createAccount.mock.calls[0]![1]
    expect(first.openingBalanceMinor).toBe('12345')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(mocks.createAccount.mock.calls[1]![1].operationId).toBe(first.operationId)
    expect(wrapper.findAll('.account-card')).toHaveLength(1)
    expect(wrapper.find('form').exists()).toBe(false)
  })
  it('edits metadata without sending currency or opening balance to the update endpoint', async () => {
    mocks.listAccounts.mockResolvedValue([cash])
    mocks.updateAccount.mockResolvedValue({ ...cash, name: 'Cartera' })
    const wrapper = mount(AccountsPanel, { props: { workspace } })
    await flushPromises()
    await wrapper.get('button[aria-label="Editar Efectivo"]').trigger('click')
    expect(wrapper.find('[name="openingBalance"]').exists()).toBe(false)
    await wrapper.get('[name="accountName"]').setValue('Cartera')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(mocks.updateAccount).toHaveBeenCalledWith(
      workspace.id,
      cash.id,
      { name: 'Cartera', kind: 'cash', includeInTotal: true },
      expect.any(AbortSignal),
    )
  })
  it('does not show write controls to viewers', async () => {
    mocks.listAccounts.mockResolvedValue([cash])
    const wrapper = mount(AccountsPanel, { props: { workspace: { ...workspace, role: 'viewer' } } })
    await flushPromises()
    expect(wrapper.find('.section-heading button').exists()).toBe(false)
    expect(wrapper.find('button[aria-label="Editar Efectivo"]').exists()).toBe(false)
  })
  it('rejects invalid monetary input before emitting a save', async () => {
    const wrapper = mount(AccountForm, {
      props: { account: null, busy: false, defaultCurrency: 'HNL' },
    })
    await wrapper.get('[name="accountName"]').setValue('Efectivo')
    await wrapper.get('[name="openingBalance"]').setValue('12.345')
    await wrapper.get('form').trigger('submit')
    expect(wrapper.emitted('save')).toBeUndefined()
    expect(wrapper.get('[role="alert"]').text()).toContain('máximo dos decimales')
  })
})
