import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { computed, reactive } from 'vue'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import SettingsView from '../modules/finance/settings/SettingsView.vue'
import { workspaceKey } from '../modules/finance/workspace'
import { useToastStore } from '../stores/toasts'
import { useUiStore } from '../stores/ui'

const mocks = vi.hoisted(() => ({
  identity: vi.fn<(...args: unknown[]) => Promise<unknown>>(),
  request: vi.fn<(...args: unknown[]) => Promise<unknown>>(),
}))
vi.mock('../lib/api', () => ({ getIdentity: mocks.identity, apiRequest: mocks.request }))

let wrapper: VueWrapper | undefined
function render(role = 'owner') {
  const workspace = reactive({ id: 'ws', name: 'Personal', base_currency: 'HNL', role })
  wrapper = mount(SettingsView, {
    attachTo: document.body,
    global: { provide: { [workspaceKey as symbol]: computed(() => workspace) } },
  })
  return { wrapper, workspace }
}
/** Escribe en un selector con búsqueda y elige la opción por su texto. */
async function choose(label: string, query: string, option: string) {
  const input = wrapper!
    .findAll('input[role="combobox"]')
    .find((i) => i.element.closest('.field')?.textContent?.includes(label))!
  await input.trigger('click')
  await input.setValue(query)
  const item = wrapper!.findAll('[role="option"]').find((o) => o.text().includes(option))
  if (!item) throw new Error(`No hay una opción «${option}»`)
  await item.trigger('click')
}

beforeEach(() => {
  setActivePinia(createPinia())
  vi.resetAllMocks()
  mocks.identity.mockResolvedValue({ profile: { display_name: 'Test', timezone: 'UTC' } })
  mocks.request.mockResolvedValue({ name: 'Renamed', base_currency: 'USD' })
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
})

describe('Configuración', () => {
  it('shows the creator credits', async () => {
    render()
    await flushPromises()
    expect(wrapper!.get('[aria-label="Acerca de Pisto"]').text()).toContain('Hecho por Marvin García')
  })
  it('saves profile and workspace independently and refreshes shared labels', async () => {
    const { workspace } = render()
    await flushPromises()
    await wrapper!.findAll('form')[0]!.trigger('submit')
    await flushPromises()
    expect(mocks.request).toHaveBeenCalledWith(
      '/me/settings',
      expect.objectContaining({
        method: 'PATCH',
        body: JSON.stringify({ displayName: 'Test', timezone: 'UTC' }),
      }),
    )
    const ui = useUiStore()
    expect(ui.profileVersion).toBe(1)
    await wrapper!.findAll('form')[1]!.trigger('submit')
    await flushPromises()
    expect(workspace.name).toBe('Renamed')
    expect(workspace.base_currency).toBe('USD')
    expect(useToastStore().toasts.map((t) => t.message)).toContain('Cambios guardados.')
    expect(ui.dataVersion).toBe(2)
  })

  it('lets the time zone and the base currency be searched instead of typed', async () => {
    render()
    await flushPromises()
    await choose('Zona horaria', 'tegucigalpa', 'Tegucigalpa')
    await choose('Moneda base', 'dolar', 'USD')
    await wrapper!.findAll('form')[0]!.trigger('submit')
    await flushPromises()
    expect(mocks.request).toHaveBeenCalledWith(
      '/me/settings',
      expect.objectContaining({
        body: JSON.stringify({ displayName: 'Test', timezone: 'America/Tegucigalpa' }),
      }),
    )
    await wrapper!.findAll('form')[1]!.trigger('submit')
    await flushPromises()
    expect(mocks.request).toHaveBeenLastCalledWith(
      '/workspaces/ws/settings',
      expect.objectContaining({
        body: JSON.stringify({ name: 'Personal', baseCurrency: 'USD' }),
      }),
    )
  })

  it('no longer repeats the theme control here', async () => {
    render()
    await flushPromises()
    expect(wrapper!.text()).not.toContain('Apariencia')
    expect(wrapper!.find('.theme-control').exists()).toBe(false)
  })

  it('allows own profile settings but disables workspace writes for viewers', async () => {
    render('viewer')
    await flushPromises()
    expect(wrapper!.findAll('form')[1]!.find('button').exists()).toBe(false)
    expect(wrapper!.findAll('form')[1]!.get('input').attributes('disabled')).toBeDefined()
    expect(
      wrapper!.findAll('form')[1]!.get('input[role="combobox"]').attributes('disabled'),
    ).toBeDefined()
    expect(wrapper!.findAll('form')[0]!.find('button').exists()).toBe(true)
  })

  it('explains a failed load, with a retry, and a failed save', async () => {
    mocks.identity.mockRejectedValueOnce(new Error('No pudimos cargar tu perfil.'))
    render()
    await flushPromises()
    expect(wrapper!.get('[role="alert"]').text()).toContain('No pudimos cargar tu perfil.')
    await wrapper!.get('[role="alert"] button').trigger('click')
    await flushPromises()
    expect(wrapper!.findAll('form')).toHaveLength(2)
    mocks.request.mockRejectedValueOnce(new Error('Zona no válida.'))
    await wrapper!.findAll('form')[0]!.trigger('submit')
    await flushPromises()
    expect(wrapper!.get('[role="alert"]').text()).toContain('Zona no válida.')
  })
})
