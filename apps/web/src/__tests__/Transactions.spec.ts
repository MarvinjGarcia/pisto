import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import MovementForm from '../components/MovementForm.vue'
import TransactionsPanel from '../components/TransactionsPanel.vue'
import type { Account } from '../lib/accounts'
import type { Category } from '../lib/categories'
import type {
  Movement,
  MovementChanges,
  MovementFilters,
  MovementPage,
  MovementRevision,
} from '../lib/transactions'
const mocks = vi.hoisted(() => ({
  listAccounts: vi.fn<(ws: string, signal?: AbortSignal) => Promise<Account[]>>(),
  listCategories: vi.fn<(ws: string, signal?: AbortSignal) => Promise<Category[]>>(),
  listMovements:
    vi.fn<(ws: string, filters: MovementFilters, signal?: AbortSignal) => Promise<MovementPage>>(),
  createMovement:
    vi.fn<
      (
        ws: string,
        data: MovementChanges & { operationId: string },
        signal?: AbortSignal,
      ) => Promise<Movement>
    >(),
  updateMovement:
    vi.fn<
      (ws: string, id: string, data: MovementChanges, signal?: AbortSignal) => Promise<Movement>
    >(),
  cancelMovement: vi.fn<(ws: string, id: string, signal?: AbortSignal) => Promise<Movement>>(),
  getMovementRevisions:
    vi.fn<(ws: string, id: string, signal?: AbortSignal) => Promise<MovementRevision[]>>(),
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
const workspace = { id: 'ws', name: 'Personal', base_currency: 'HNL', role: 'owner' }
const cash: Account = {
  id: 'cash',
  workspace_id: 'ws',
  name: 'Cash',
  kind: 'cash',
  currency: 'HNL',
  include_in_total: true,
  balance_minor: '10000',
}
const accounts = [
  cash,
  { ...cash, id: 'bank', name: 'Bank' },
  { ...cash, id: 'usd', name: 'USD', currency: 'USD' },
]
const food: Category = {
  id: 'food',
  workspace_id: 'ws',
  name: 'Food',
  kind: 'expense',
  color: '#18864b',
  icon: 'tag',
}
const categories = [food, { ...food, id: 'salary', name: 'Salary', kind: 'income' as const }]
const movement: Movement = {
  id: 'expense',
  kind: 'expense',
  category_id: 'food',
  category_name: 'Food',
  occurred_at: '2026-10-09T18:00:00Z',
  note: 'Lunch',
  deleted_at: null,
  entries: [{ account_id: 'cash', account_name: 'Cash', currency: 'HNL', amount_minor: '-1250' }],
}
const page: MovementPage = {
  items: [movement],
  total: 1,
  limit: 25,
  offset: 0,
  summary: [{ currency: 'HNL', income_minor: '10000', expense_minor: '1250' }],
}
describe('functional movement workflow', () => {
  it('does not offer archived resources for new movements', async () => {
    const wrapper = mount(MovementForm, {
      props: {
        movement: null,
        busy: false,
        accounts: [{ ...cash, archived_at: '2026-10-09T12:00:00Z' }, accounts[1]!],
        categories: [{ ...food, archived_at: '2026-10-09T12:00:00Z' }],
      },
    })
    expect(
      wrapper
        .get('[name="movementAccount"]')
        .findAll('option')
        .map((o) => o.attributes('value')),
    ).not.toContain('cash')
    expect(wrapper.get('[name="movementCategory"]').findAll('option')).toHaveLength(1)
    wrapper.unmount()
  })
  it('refreshes history and lookups when accounts or categories change', async () => {
    mocks.listAccounts.mockResolvedValue(accounts)
    mocks.listCategories.mockResolvedValue(categories)
    mocks.listMovements.mockResolvedValue(page)
    const wrapper = mount(TransactionsPanel, { props: { workspace, lookupVersion: 0 } })
    await flushPromises()
    const count = mocks.listMovements.mock.calls.length
    await wrapper.setProps({ lookupVersion: 1 })
    await flushPromises()
    expect(mocks.listMovements.mock.calls.length).toBe(count + 1)
    wrapper.unmount()
  })
  beforeEach(() => {
    vi.restoreAllMocks()
    vi.resetAllMocks()
    mocks.listAccounts.mockResolvedValue(accounts)
    mocks.listCategories.mockResolvedValue(categories)
    mocks.listMovements.mockResolvedValue(page)
    mocks.createMovement.mockResolvedValue(movement)
    mocks.updateMovement.mockResolvedValue(movement)
    mocks.cancelMovement.mockResolvedValue({ ...movement, deleted_at: new Date().toISOString() })
    mocks.getMovementRevisions.mockResolvedValue([])
  })
  it('emits exact amounts and the correct category for expenses', async () => {
    const wrapper = mount(MovementForm, {
      props: { movement: null, accounts, categories, busy: false },
    })
    expect(wrapper.get('[name="movementCategory"]').text()).not.toContain('Salary')
    await wrapper.get('[name="movementCategory"]').setValue('food')
    await wrapper.get('[name="movementAmount"]').setValue('12.50')
    await wrapper.get('form').trigger('submit')
    expect(wrapper.emitted('save')?.[0]?.[0]).toMatchObject({
      kind: 'expense',
      amountMinor: '1250',
      accountId: 'cash',
      categoryId: 'food',
    })
  })
  it('restricts transfer destinations and resets incompatible category choices', async () => {
    const wrapper = mount(MovementForm, {
      props: { movement: null, accounts, categories, busy: false },
    })
    await wrapper.get('[name="movementCategory"]').setValue('food')
    await wrapper.get('[name="movementKind"]').setValue('transfer')
    expect(wrapper.find('[name="movementCategory"]').exists()).toBe(false)
    expect(wrapper.get('[name="movementDestination"]').text()).toContain('Bank')
    expect(wrapper.get('[name="movementDestination"]').text()).not.toContain('USD')
    await wrapper.get('[name="movementDestination"]').setValue('bank')
    await wrapper.get('[name="movementAmount"]').setValue('25')
    await wrapper.get('form').trigger('submit')
    const emitted = wrapper.emitted('save')?.[0]?.[0]
    expect(emitted).toMatchObject({
      kind: 'transfer',
      destinationAccountId: 'bank',
      amountMinor: '2500',
    })
    expect(emitted).not.toHaveProperty('categoryId')
  })
  it('blocks zero and negative monetary input', async () => {
    const wrapper = mount(MovementForm, {
      props: { movement: null, accounts, categories, busy: false },
    })
    await wrapper.get('[name="movementCategory"]').setValue('food')
    for (const amount of ['0', '-10']) {
      await wrapper.get('[name="movementAmount"]').setValue(amount)
      await wrapper.get('form').trigger('submit')
      expect(wrapper.get('[role="alert"]').text()).toContain('mayor que cero')
    }
    expect(wrapper.emitted('save')).toBeUndefined()
  })
  it('lists exact summaries and retries creation without changing its operation ID', async () => {
    mocks.createMovement
      .mockRejectedValueOnce(new Error('Network error'))
      .mockResolvedValueOnce(movement)
    const wrapper = mount(TransactionsPanel, { props: { workspace, lookupVersion: 0 } })
    await flushPromises()
    expect(wrapper.get('.account-totals').text()).toContain('87.50 HNL')
    await wrapper.get('.section-heading > button').trigger('click')
    await wrapper.get('[name="movementCategory"]').setValue('food')
    await wrapper.get('[name="movementAmount"]').setValue('12.50')
    await wrapper.get('.movement-form').trigger('submit')
    await flushPromises()
    const first = mocks.createMovement.mock.calls[0]![1]
    await wrapper.get('.movement-form').trigger('submit')
    await flushPromises()
    expect(mocks.createMovement.mock.calls[1]![1].operationId).toBe(first.operationId)
    expect(wrapper.emitted('changed')).toHaveLength(1)
    expect(wrapper.find('.movement-form').exists()).toBe(false)
  })
  it('allows financial corrections while locking the movement kind', async () => {
    const wrapper = mount(TransactionsPanel, { props: { workspace, lookupVersion: 0 } })
    await flushPromises()
    await wrapper.get('button[aria-label="Editar movimiento expense"]').trigger('click')
    expect(wrapper.get('[name="movementKind"]').attributes('disabled')).toBeDefined()
    await wrapper.get('[name="movementAmount"]').setValue('15.25')
    await wrapper.get('.movement-form').trigger('submit')
    await flushPromises()
    expect(mocks.updateMovement).toHaveBeenCalledWith(
      'ws',
      'expense',
      expect.objectContaining({ amountMinor: '1525', kind: 'expense' }),
      expect.any(AbortSignal),
    )
  })
  it('requires confirmation for cancellation and refreshes balances after success', async () => {
    const confirm = vi.spyOn(window, 'confirm').mockReturnValueOnce(false).mockReturnValueOnce(true)
    const wrapper = mount(TransactionsPanel, { props: { workspace, lookupVersion: 0 } })
    await flushPromises()
    await wrapper.get('button[aria-label="Anular movimiento expense"]').trigger('click')
    expect(mocks.cancelMovement).not.toHaveBeenCalled()
    await wrapper.get('button[aria-label="Anular movimiento expense"]').trigger('click')
    await flushPromises()
    expect(confirm).toHaveBeenCalledTimes(2)
    expect(mocks.cancelMovement).toHaveBeenCalledWith('ws', 'expense', expect.any(AbortSignal))
    expect(wrapper.emitted('changed')).toHaveLength(1)
  })
  it('sends account and date filters with an exclusive upper boundary', async () => {
    const wrapper = mount(TransactionsPanel, { props: { workspace, lookupVersion: 0 } })
    await flushPromises()
    await wrapper.get('[name="filterAccount"]').setValue('cash')
    await wrapper.get('[name="filterFrom"]').setValue('2026-10-09')
    await wrapper.get('[name="filterTo"]').setValue('2026-10-09')
    await wrapper.get('.history-filters').trigger('submit')
    await flushPromises()
    const calls = mocks.listMovements.mock.calls
    const filters = calls[calls.length - 1]![1]
    expect(filters.accountId).toBe('cash')
    expect(new Date(filters.to!).getTime() - new Date(filters.from!).getTime()).toBe(86400000)
  })
  it('keeps viewers read-only', async () => {
    const wrapper = mount(TransactionsPanel, {
      props: { workspace: { ...workspace, role: 'viewer' }, lookupVersion: 0 },
    })
    await flushPromises()
    expect(wrapper.find('.section-heading > button').exists()).toBe(false)
    expect(wrapper.find('button[aria-label="Editar movimiento expense"]').exists()).toBe(false)
  })
})
