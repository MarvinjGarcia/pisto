import { beforeEach, afterEach, describe, it, expect, vi } from 'vitest'
import { mount, flushPromises, type VueWrapper } from '@vue/test-utils'
import { computed, ref } from 'vue'
import { createPinia, setActivePinia } from 'pinia'
import { createMemoryHistory, createRouter } from 'vue-router'
import WorkspacesView from '../modules/finance/workspaces/WorkspacesView.vue'
import { workspaceManagerKey } from '../modules/finance/workspaces/manager'
import { ApiError } from '../lib/api'
import { useConfirmStore } from '../stores/confirm'
import { useToastStore } from '../stores/toasts'

type Space = { id: string; name: string; base_currency: string; role: string }
const mocks = vi.hoisted(() => ({
  apiRequest:
    vi.fn<(path: string, request: { method: string; body: string }) => Promise<unknown>>(),
}))
vi.mock('../lib/api', async (original) => ({
  ...(await original<typeof import('../lib/api')>()),
  ...mocks,
}))
let wrapper: VueWrapper | undefined
const select = vi.fn<(id: string) => Promise<void>>()
const refresh = vi.fn<(preferred?: string) => Promise<void>>()
const busy = ref(false)
const active = ref('one')
const spaces = ref<Space[]>([])
async function render(url = '/') {
  const router = createRouter({
    history: createMemoryHistory(),
    routes: [{ path: '/', component: WorkspacesView }],
  })
  await router.push(url)
  wrapper = mount(
    { template: '<RouterView />' },
    {
      attachTo: document.body,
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
  return router
}
const body = () => document.body
const nameInput = () => body().querySelector<HTMLInputElement>('#space-name')
async function type(value: string) {
  nameInput()!.value = value
  nameInput()!.dispatchEvent(new Event('input', { bubbles: true }))
  await flushPromises()
}
async function press(selector: string) {
  body().querySelector<HTMLElement>(selector)!.click()
  await flushPromises()
}
const sent = (index = 0) => JSON.parse(mocks.apiRequest.mock.calls[index]![1].body)

beforeEach(() => {
  setActivePinia(createPinia())
  vi.resetAllMocks()
  refresh.mockResolvedValue()
  busy.value = false
  active.value = 'one'
  spaces.value = [
    { id: 'one', name: 'Personal', base_currency: 'HNL', role: 'owner' },
    { id: 'two', name: 'Compartido', base_currency: 'USD', role: 'viewer' },
  ]
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
})

describe('Espacios', () => {
  it('says which one is in use and the role when it matters, and a tap changes it', async () => {
    await render()
    const rows = wrapper!.findAll('.space-row')
    expect(rows.map((row) => row.get('small').text())).toEqual([
      'HNL · En uso',
      'USD · Solo lectura',
    ])
    expect(rows[0]!.attributes('aria-current')).toBe('true')
    await rows[1]!.trigger('click')
    expect(select).toHaveBeenCalledWith('two')
  })

  it('creates one with the starting categories and moves to it', async () => {
    mocks.apiRequest.mockResolvedValue({
      id: 'new',
      name: 'Viaje',
      base_currency: 'HNL',
      role: 'owner',
    })
    // Como llega desde el selector de arriba.
    const router = await render('/?create=1')
    expect(router.currentRoute.value.query).toEqual({})
    await type('Viaje')
    await press('form [type="submit"]')
    expect(mocks.apiRequest).toHaveBeenCalledTimes(1)
    expect(mocks.apiRequest.mock.calls[0]![0]).toBe('/workspaces')
    expect(sent()).toMatchObject({ name: 'Viaje', baseCurrency: 'HNL', defaultCategories: true })
    expect(sent().operationId).toMatch(/^[a-f0-9-]{36}$/)
    expect(refresh).toHaveBeenCalledWith('new')
    expect(nameInput()).toBeNull()
    expect(useToastStore().toasts.map((t) => t.message)).toContain('Ya estás en «Viaje».')
  })

  it('repeats the same request when the answer never came, and never a second space', async () => {
    mocks.apiRequest.mockRejectedValue(new ApiError('Sin respuesta', 0))
    await render()
    await press('.page-head button')
    await type('Viaje')
    await press('form [type="submit"]')
    expect(body().querySelector('form [role="alert"]')!.textContent).toContain('no se duplica')
    expect(nameInput()!.disabled).toBe(true)
    await press('form [type="submit"]')
    expect(sent(0)).toEqual(sent(1))
    await press('form .btn-ghost')
    expect(useConfirmStore().state?.title).toBe('¿Salir sin confirmar?')
    expect(refresh).not.toHaveBeenCalled()
    useConfirmStore().answer(true)
    await flushPromises()
    // La lista dice si llegó a crearse.
    expect(refresh).toHaveBeenCalledOnce()
  })

  it('edits the name, and asks before dropping the changes', async () => {
    mocks.apiRequest.mockResolvedValue({ id: 'one', name: 'Nuevo nombre', base_currency: 'HNL' })
    await render()
    await press('[aria-label="Editar Personal"]')
    await type('Nuevo nombre')
    await press('form .btn-ghost')
    expect(useConfirmStore().state?.title).toBe('¿Salir sin guardar?')
    useConfirmStore().answer(false)
    await flushPromises()
    expect(nameInput()).not.toBeNull()
    await press('form [type="submit"]')
    expect(mocks.apiRequest.mock.calls[0]![0]).toBe('/workspaces/one/settings')
    expect(sent()).toEqual({ name: 'Nuevo nombre', baseCurrency: 'HNL' })
    expect(refresh).toHaveBeenCalledWith(undefined)
  })

  it('lets anyone change the color here, without touching the shared data', async () => {
    await render()
    await press('[aria-label="Editar Compartido"]')
    expect(nameInput()).toBeNull()
    expect(body().querySelector('[name="space-currency"]')).toBeNull()
    await press('[name="space-color"][value="#8e2f5a"]')
    await press('form [type="submit"]')
    expect(mocks.apiRequest).not.toHaveBeenCalled()
    expect(JSON.parse(localStorage.getItem('pisto.spaceStyles')!)).toMatchObject({
      two: { color: '#8e2f5a' },
    })
    expect(wrapper!.findAll<HTMLElement>('.space-mark')[1]!.element.style.background).toBe(
      'rgb(142, 47, 90)',
    )
  })
})
