import { describe, it, expect, vi, beforeEach } from 'vitest'
import { computed, reactive } from 'vue'
import { mount, flushPromises } from '@vue/test-utils'
import StatisticsView from '../modules/finance/statistics/StatisticsView.vue'
import SettingsView from '../modules/finance/settings/SettingsView.vue'
import { workspaceKey } from '../modules/finance/workspace'
const mocks = vi.hoisted(() => ({
  report: vi.fn<(...args: unknown[]) => Promise<unknown>>(),
  accounts: vi.fn<(...args: unknown[]) => Promise<unknown>>(),
  identity: vi.fn<(...args: unknown[]) => Promise<unknown>>(),
  request: vi.fn<(...args: unknown[]) => Promise<unknown>>(),
}))
vi.mock('../lib/statistics', () => ({ getStatistics: mocks.report }))
vi.mock('../lib/accounts', () => ({ listAccounts: mocks.accounts }))
vi.mock('../lib/api', () => ({ getIdentity: mocks.identity, apiRequest: mocks.request }))
function render(component: typeof StatisticsView | typeof SettingsView, role = 'owner') {
  const workspace = reactive({ id: 'ws', name: 'Personal', base_currency: 'HNL', role })
  const wrapper = mount(component, {
    global: {
      provide: { [workspaceKey as symbol]: computed(() => workspace) },
      stubs: { ThemeControl: true },
    },
  })
  return { wrapper, workspace }
}
beforeEach(() => {
  vi.resetAllMocks()
  mocks.accounts.mockResolvedValue([{ id: 'cash', name: 'Cash', currency: 'HNL' }])
  mocks.report.mockResolvedValue({
    timezone: 'America/Tegucigalpa',
    from: '2026-10-01',
    to: '2026-10-31',
    totals: [{ currency: 'HNL', income: '10000', expense: '1500', net: '8500', count: 2 }],
    monthly: [{ month: '2026-10', currency: 'HNL', income: '10000', expense: '1500', net: '8500' }],
    categories: [
      { currency: 'HNL', kind: 'expense', id: 'food', name: 'Food', amount: '1500', count: 1 },
    ],
  })
  mocks.identity.mockResolvedValue({ profile: { display_name: 'Test', timezone: 'UTC' } })
  mocks.request.mockResolvedValue({ name: 'Renamed', base_currency: 'USD' })
})
describe('statistics module', () => {
  it('renders amounts, labeled charts, categories and sends selected filters', async () => {
    const { wrapper } = render(StatisticsView)
    await flushPromises()
    expect(wrapper.text()).toContain('85.00 HNL')
    expect(wrapper.text()).toContain('Food')
    expect(wrapper.findAll('.chart-bar')).toHaveLength(3)
    await wrapper.get('input[type="date"]').setValue('2026-10-01')
    await wrapper.findAll('input[type="date"]')[1]!.setValue('2026-10-31')
    await wrapper.findAll('select')[0]!.setValue('cash')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(mocks.report).toHaveBeenLastCalledWith(
      'ws',
      expect.objectContaining({ accountId: 'cash', from: '2026-10-01', to: '2026-10-31' }),
      expect.any(AbortSignal),
    )
    wrapper.unmount()
  })
  it('handles empty reports and request errors without retaining stale amounts', async () => {
    mocks.report.mockResolvedValueOnce({ totals: [], categories: [], monthly: [], timezone: 'UTC' })
    const { wrapper } = render(StatisticsView)
    await flushPromises()
    expect(wrapper.text()).toContain('No hay ingresos o gastos')
    mocks.report.mockRejectedValueOnce(new Error('Unavailable'))
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe('Unavailable')
    wrapper.unmount()
  })
})
describe('settings module', () => {
  it('saves profile and workspace independently and refreshes shared workspace labels', async () => {
    const { wrapper, workspace } = render(SettingsView)
    await flushPromises()
    await wrapper.findAll('form')[0]!.trigger('submit')
    await flushPromises()
    expect(mocks.request).toHaveBeenCalledWith(
      '/me/settings',
      expect.objectContaining({
        method: 'PATCH',
        body: JSON.stringify({ displayName: 'Test', timezone: 'UTC' }),
      }),
    )
    await wrapper.findAll('form')[1]!.trigger('submit')
    await flushPromises()
    expect(workspace.name).toBe('Renamed')
    expect(workspace.base_currency).toBe('USD')
    expect(wrapper.text()).toContain('Cambios guardados')
    wrapper.unmount()
  })
  it('allows own profile settings but disables workspace writes for viewers', async () => {
    const { wrapper } = render(SettingsView, 'viewer')
    await flushPromises()
    expect(wrapper.findAll('form')[1]!.find('button').exists()).toBe(false)
    expect(wrapper.findAll('form')[1]!.get('input').attributes('disabled')).toBeDefined()
    expect(wrapper.findAll('form')[0]!.find('button').exists()).toBe(true)
    wrapper.unmount()
  })
})
