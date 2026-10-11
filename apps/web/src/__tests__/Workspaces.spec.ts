import { beforeEach, afterEach, describe, it, expect, vi } from 'vitest'
import { mount, flushPromises, type VueWrapper } from '@vue/test-utils'
import { computed, ref } from 'vue'
import { createPinia, setActivePinia } from 'pinia'
import { createMemoryHistory, createRouter } from 'vue-router'
import WorkspacesView from '../modules/finance/workspaces/WorkspacesView.vue'
import { workspaceManagerKey } from '../modules/finance/workspaces/manager'
import { useConfirmStore } from '../stores/confirm'
const mocks = vi.hoisted(() => ({
  apiRequest:
    vi.fn<
      (
        path: string,
        request: { method: string; body: string },
      ) => Promise<{ id: string; name: string; base_currency: string; role: string }>
    >(),
}))
vi.mock('../lib/api', () => mocks)
let wrapper: VueWrapper | undefined
const select = vi.fn<(id: string) => Promise<void>>(),
  refresh = vi.fn<(preferred?: string) => Promise<void>>(),
  busy = ref(false),
  active = ref('one')
const spaces = ref([
  { id: 'one', name: 'Personal', base_currency: 'HNL', role: 'owner' },
  { id: 'two', name: 'Compartido', base_currency: 'USD', role: 'viewer' },
])
async function render() {
  const router = createRouter({
    history: createMemoryHistory(),
    routes: [{ path: '/', component: WorkspacesView }],
  })
  await router.push('/')
  await router.isReady()
  wrapper = mount(
    { template: '<RouterView />' },
    {
      global: {
        plugins: [router],
        provide: {
          [workspaceManagerKey as symbol]: {
            spaces: computed(() => spaces.value),
            active: computed(() => active.value),
            select,
            refresh,
            busy,
          },
        },
      },
    },
  )
  await flushPromises()
  return wrapper
}
beforeEach(() => {
  setActivePinia(createPinia())
  vi.resetAllMocks()
  busy.value = false
  active.value = 'one'
})
afterEach(() => wrapper?.unmount())
describe('Espacios', () => {
  it('shows active space, restricts editing by role, and opens another space', async () => {
    await render()
    expect(wrapper!.text()).toContain('Activo')
    expect(wrapper!.findAll('li button').filter((b) => b.text() === 'Editar')).toHaveLength(1)
    await wrapper!
      .findAll('li button')
      .find((b) => b.text() === 'Abrir espacio')!
      .trigger('click')
    expect(select).toHaveBeenCalledWith('two')
  })
  it('creates with optional categories and activates the result', async () => {
    mocks.apiRequest.mockResolvedValue({
      id: 'new',
      name: 'Viaje',
      base_currency: 'HNL',
      role: 'owner',
    })
    await render()
    await wrapper!.get('.page-head button').trigger('click')
    await wrapper!.get('input[maxlength]').setValue('Viaje')
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(mocks.apiRequest).toHaveBeenCalledTimes(1)
    const [path, request] = mocks.apiRequest.mock.calls[0]!
    expect(path).toBe('/workspaces')
    expect(JSON.parse(request.body)).toMatchObject({
      name: 'Viaje',
      baseCurrency: 'HNL',
      defaultCategories: true,
    })
    expect(JSON.parse(request.body).operationId).toMatch(/^[a-f0-9-]{36}$/)
    expect(refresh).toHaveBeenCalledWith('new')
    expect(wrapper!.find('form').exists()).toBe(false)
  })
  it('reuses the creation receipt after network uncertainty without changing the payload', async () => {
    mocks.apiRequest.mockRejectedValue(new Error('Sin respuesta'))
    await render()
    await wrapper!.get('.page-head button').trigger('click')
    await wrapper!.get('input[maxlength]').setValue('Viaje')
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper!.get('input[maxlength]').attributes('disabled')).toBeDefined()
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(mocks.apiRequest.mock.calls[0]![1].body).toBe(mocks.apiRequest.mock.calls[1]![1].body)
    expect(refresh).not.toHaveBeenCalled()
  })
  it('edits metadata without changing permissions and warns before discarding', async () => {
    mocks.apiRequest.mockResolvedValue({
      id: 'one',
      name: 'Nuevo nombre',
      base_currency: 'HNL',
      role: 'owner',
    })
    await render()
    await wrapper!
      .findAll('li button')
      .find((b) => b.text() === 'Editar')!
      .trigger('click')
    await wrapper!.get('input[maxlength]').setValue('Nuevo nombre')
    await wrapper!.get('form button[type="button"]').trigger('click')
    expect(useConfirmStore().state?.title).toBe('¿Descartar cambios?')
    useConfirmStore().answer(false)
    await flushPromises()
    expect(wrapper!.find('form').exists()).toBe(true)
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(mocks.apiRequest.mock.calls[0]![0]).toBe('/workspaces/one/settings')
    expect(JSON.parse(mocks.apiRequest.mock.calls[0]![1].body)).toEqual({
      name: 'Nuevo nombre',
      baseCurrency: 'HNL',
    })
  })
})
