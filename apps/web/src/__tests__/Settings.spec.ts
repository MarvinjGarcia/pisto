import { describe, it, expect, vi, beforeEach } from 'vitest'
import { computed, reactive } from 'vue'
import { mount, flushPromises } from '@vue/test-utils'
import SettingsView from '../modules/finance/settings/SettingsView.vue'
import { workspaceKey } from '../modules/finance/workspace'
const mocks = vi.hoisted(() => ({
  accounts: vi.fn<(...args: unknown[]) => Promise<unknown>>(),
  identity: vi.fn<(...args: unknown[]) => Promise<unknown>>(),
  request: vi.fn<(...args: unknown[]) => Promise<unknown>>(),
}))
vi.mock('../lib/accounts', () => ({ listAccounts: mocks.accounts }))
vi.mock('../lib/api', () => ({ getIdentity: mocks.identity, apiRequest: mocks.request }))
function render(component: typeof SettingsView, role = 'owner') {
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
  mocks.identity.mockResolvedValue({ profile: { display_name: 'Test', timezone: 'UTC' } })
  mocks.request.mockResolvedValue({ name: 'Renamed', base_currency: 'USD' })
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
