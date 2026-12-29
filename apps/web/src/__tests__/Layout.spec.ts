import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { createMemoryHistory, createRouter } from 'vue-router'
import type { Identity } from '../lib/api'
import type { PendingMovement } from '../lib/inbox'
import WorkspaceLayout from '../layouts/WorkspaceLayout.vue'
import WorkspacePicker from '../components/layout/WorkspacePicker.vue'
import { useThemeStore } from '../stores/theme'
import { useInboxStore } from '../stores/inbox'
import { useUiStore } from '../stores/ui'
import { useConfirmStore } from '../stores/confirm'
import { pendingWrites } from '../lib/pendingWrites'
import { useWorkspace } from '../modules/finance/workspace'

const mocks = vi.hoisted(() => ({
  getIdentity: vi.fn<() => Promise<Identity>>(),
  listPending: vi.fn<(ws: string) => Promise<PendingMovement[]>>(),
}))
vi.mock('../lib/inbox', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/inbox')>()),
  listPending: mocks.listPending,
}))
vi.mock('../lib/api', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/api')>()),
  getIdentity: mocks.getIdentity,
}))
// El panel de registro tiene su propia prueba.
vi.mock('../components/MovementSheet.vue', () => ({
  default: { props: ['workspace'], template: '<div data-testid="sheet">{{ workspace.id }}</div>' },
}))

const owner = { id: 'one', name: 'Personal', base_currency: 'HNL', role: 'owner' }
const other = { id: 'two', name: 'Respaldo', base_currency: 'USD', role: 'viewer' }
const identity = (workspaces = [owner, other]): Identity => ({
  user: { id: 'u1', email: 'marvin@example.invalid' },
  profile: { id: 'u1', display_name: 'Marvin García', timezone: 'America/Tegucigalpa' },
  workspaces,
})
const Page = {
  setup() {
    const workspace = useWorkspace()
    return { workspace }
  },
  template: '<p data-testid="page">{{ workspace.name }}</p>',
}

let wrapper: VueWrapper | undefined
let router: ReturnType<typeof createRouter>
async function mountLayout(path = '/dashboard', data = identity()) {
  mocks.getIdentity.mockResolvedValue(data)
  router = createRouter({
    history: createMemoryHistory(),
    routes: [
      {
        path: '/dashboard',
        component: WorkspaceLayout,
        meta: { requiresAuth: true },
        children: [
          { path: '', component: Page },
          { path: 'accounts', component: Page },
          { path: 'transactions', component: Page },
          { path: 'statistics', component: Page },
          { path: 'pending', component: Page },
          { path: 'categories', component: Page },
          { path: 'settings', component: Page },
          { path: 'imports', component: Page },
          { path: 'backups', component: Page },
          { path: 'spaces', name: 'spaces', component: Page },
        ],
      },
      { path: '/login', component: { template: '<div />' } },
    ],
  })
  await router.push(path)
  await router.isReady()
  wrapper = mount(
    { template: '<RouterView />' },
    { attachTo: document.body, global: { plugins: [router] } },
  )
  await flushPromises()
  return wrapper
}
const key = (init: KeyboardEventInit) => window.dispatchEvent(new KeyboardEvent('keydown', init))
const body = () => document.body

beforeEach(() => {
  setActivePinia(createPinia())
  vi.clearAllMocks()
  localStorage.clear()
  mocks.listPending.mockResolvedValue([])
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  body().innerHTML = ''
})

describe('estructura del espacio de trabajo', () => {
  it('does not change workspaces while a write is pending', async () => {
    await mountLayout()
    pendingWrites.value = 1
    try {
      wrapper!.getComponent(WorkspacePicker).vm.$emit('select', 'two')
      await flushPromises()
      expect(wrapper!.get('[data-testid="page"]').text()).toBe('Personal')
      expect(wrapper!.get('[aria-label="Espacio activo"]').attributes('disabled')).toBeDefined()
    } finally {
      pendingWrites.value = 0
    }
  })
  it('does not reuse the selection of another user or the legacy global preference', async () => {
    localStorage.setItem('pisto.workspace.u1', 'two')
    localStorage.setItem('pisto.workspace', 'two')
    await mountLayout('/dashboard', { ...identity(), user: { id: 'u2' } })
    expect(wrapper!.get('[data-testid="page"]').text()).toBe('Personal')
    expect(localStorage.getItem('pisto.workspace.u2')).toBe('one')
  })
  it('asks before changing after editing and cancels without altering the active space', async () => {
    await mountLayout()
    await wrapper!.get('main').trigger('input')
    wrapper!.getComponent(WorkspacePicker).vm.$emit('select', 'two')
    await flushPromises()
    expect(useConfirmStore().state?.title).toBe('¿Cambiar de espacio?')
    useConfirmStore().answer(false)
    await flushPromises()
    expect(wrapper!.get('[data-testid="page"]').text()).toBe('Personal')
    wrapper!.getComponent(WorkspacePicker).vm.$emit('select', 'two')
    await flushPromises()
    useConfirmStore().answer(true)
    await flushPromises()
    expect(wrapper!.get('[data-testid="page"]').text()).toBe('Respaldo')
    expect(router.currentRoute.value.query.workspace).toBe('two')
  })
  it('shows only the active module, for the remembered space', async () => {
    localStorage.setItem('pisto.workspace.u1', 'two')
    await mountLayout()
    expect(wrapper!.get('[data-testid="page"]').text()).toBe('Respaldo')
    expect(wrapper!.findAll('[data-testid="page"]')).toHaveLength(1)
  })

  it('groups the menu by Diario and Gestionar, and marks where you are', async () => {
    await mountLayout('/dashboard/transactions')
    const nav = wrapper!.get('.sidebar-nav')
    expect(nav.findAll('.sidebar-heading').map((h) => h.text())).toEqual(['Diario', 'Gestionar'])
    expect(nav.findAll('a').map((a) => a.text())).toEqual([
      'Billetera',
      'Movimientos',
      'Estadísticas',
      'Por confirmar',
      'Cuentas',
      'Categorías',
      'Espacios',
      'Respaldos',
    ])
    expect(nav.findAll('a.is-active').map((a) => a.text())).toEqual(['Movimientos'])
    expect(wrapper!.get('.sidebar-foot').text()).toContain('Configuración')
    expect(wrapper!.find('.topbar-space > a').exists()).toBe(false)
  })

  it('Billetera is only active on its own page', async () => {
    await mountLayout('/dashboard/accounts')
    expect(wrapper!.findAll('.sidebar a.is-active').map((a) => a.text())).toEqual(['Cuentas'])
  })

  it('folds the side menu, keeps icons reachable and remembers the choice', async () => {
    await mountLayout()
    const ui = useUiStore()
    const toggle = wrapper!.get('.sidebar-toggle')
    expect(toggle.attributes('aria-expanded')).toBe('true')
    await toggle.trigger('click')
    expect(ui.sidebarCollapsed).toBe(true)
    expect(localStorage.getItem('pisto.sidebar')).toBe('collapsed')
    expect(wrapper!.get('.shell').classes()).toContain('is-collapsed')
    expect(wrapper!.get('.sidebar-toggle').attributes('aria-expanded')).toBe('false')
    expect(wrapper!.get('.sidebar-nav a').attributes('aria-label')).toBe('Billetera')
  })

  it('gives editors the new-movement button and a viewer none', async () => {
    await mountLayout()
    const ui = useUiStore()
    await wrapper!.get('.sidebar-new').trigger('click')
    expect(ui.sheetOpen).toBe(true)
    expect(wrapper!.find('[data-testid="sheet"]').exists()).toBe(true)
    wrapper!.unmount()
    localStorage.setItem('pisto.workspace.u1', 'two')
    await mountLayout()
    expect(wrapper!.find('.sidebar-new').exists()).toBe(false)
    expect(wrapper!.find('.bottom-add').exists()).toBe(false)
    expect(wrapper!.find('[data-testid="sheet"]').exists()).toBe(false)
    expect(wrapper!.get('.topbar-space').text()).toContain('Solo lectura')
  })

  it('offers the same mobile bar as the app, with a central plus, and "Más" opens the rest', async () => {
    await mountLayout()
    const bar = wrapper!.get('.bottom-bar')
    expect(bar.findAll('.bottom-item').map((i) => i.text())).toEqual([
      'Billetera',
      'Movimientos',
      'Registrar',
      'Estadísticas',
      'Más',
    ])
    await bar.get('.bottom-add').trigger('click')
    expect(useUiStore().sheetOpen).toBe(true)
    await bar.findAll('.bottom-item')[4]!.trigger('click')
    await flushPromises()
    const sheet = body().querySelector('.sheet-bottom')!
    expect([...sheet.querySelectorAll('.more-name')].map((a) => a.textContent)).toEqual([
      'Cuentas',
      'Categorías',
      'Por confirmar',
      'Espacios',
      'Respaldos',
      'Configuración',
    ])
  })

  it('says how many bank notices are waiting, and drops the number as they are confirmed', async () => {
    const item = { kind: 'expense', amount_minor: '1000', currency: 'HNL' } as PendingMovement
    mocks.listPending.mockResolvedValue([
      { ...item, id: 'a' },
      { ...item, id: 'b' },
    ])
    await mountLayout()
    expect(mocks.listPending.mock.calls).toEqual([['one']])
    const link = () => wrapper!.get('.sidebar-nav a[href="/dashboard/pending"]')
    expect(link().get('.nav-count').text()).toBe('2')
    expect(link().attributes('aria-label')).toBe('Por confirmar, 2 en espera')
    expect(wrapper!.findAll('.bottom-item')[4]!.text()).toBe('Más, hay avisos por confirmar')

    useUiStore().moreOpen = true
    await flushPromises()
    const strip = body().querySelector<HTMLElement>('.sheet-bottom .pending-banner')!
    expect(strip.textContent).toContain('2 avisos del banco por confirmar')
    // Los anuncia la franja: en la lista no se repiten.
    expect(body().querySelector('.more-list')!.textContent).not.toContain('Por confirmar')
    strip.click()
    await flushPromises()
    expect(router.currentRoute.value.path).toBe('/dashboard/pending')
    expect(useUiStore().moreOpen).toBe(false)

    useInboxStore().remove('a')
    await flushPromises()
    expect(link().get('.nav-count').text()).toBe('1')
    // Algo cambió en otra parte: se vuelve a preguntar.
    mocks.listPending.mockResolvedValue([])
    useUiStore().notifyChanged()
    await flushPromises()
    expect(link().text()).toBe('Por confirmar')
  })

  it('does not ask for notices nor offer them to a viewer', async () => {
    localStorage.setItem('pisto.workspace.u1', 'two')
    await mountLayout()
    expect(mocks.listPending).not.toHaveBeenCalled()
    expect(wrapper!.find('a[href="/dashboard/pending"]').exists()).toBe(false)
  })

  it('asks again on coming back to the tab after a while', async () => {
    await mountLayout()
    document.dispatchEvent(new Event('visibilitychange'))
    expect(mocks.listPending).toHaveBeenCalledTimes(1)
    const later = vi.spyOn(Date, 'now').mockReturnValue(Date.now() + 61_000)
    document.dispatchEvent(new Event('visibilitychange'))
    later.mockRestore()
    expect(mocks.listPending).toHaveBeenCalledTimes(2)
  })

  it('marks "Más" when you are in one of its sections', async () => {
    await mountLayout('/dashboard/categories')
    expect(wrapper!.findAll('.bottom-item.is-active').map((i) => i.text())).toEqual(['Más'])
  })

  it('shrinks the mobile bar while reading down a list and brings it back going up', async () => {
    await mountLayout()
    const scrollTo = async (y: number) => {
      vi.stubGlobal('scrollY', y)
      window.dispatchEvent(new Event('scroll'))
      await flushPromises()
      return wrapper!.get('.bottom-island').classes('is-compact')
    }
    try {
      expect(await scrollTo(40)).toBe(false)
      expect(await scrollTo(400)).toBe(true)
      expect(await scrollTo(396)).toBe(true) // un temblor del dedo no cuenta
      expect(await scrollTo(300)).toBe(false)
    } finally {
      vi.unstubAllGlobals()
    }
  })

  it('has a skip link to the content', async () => {
    await mountLayout()
    expect(wrapper!.get('.skip-link').attributes('href')).toBe('#contenido')
    expect(wrapper!.get('main').attributes('id')).toBe('contenido')
  })

  it('says it clearly when there are no spaces', async () => {
    await mountLayout('/dashboard', identity([]))
    expect(wrapper!.text()).toContain('Sin espacios')
  })

  it('reports a failure to load, with a retry', async () => {
    mocks.getIdentity.mockRejectedValueOnce(new Error('Tu sesión no es válida.'))
    router = createRouter({
      history: createMemoryHistory(),
      routes: [
        {
          path: '/dashboard',
          component: WorkspaceLayout,
          children: [{ path: '', component: Page }],
        },
      ],
    })
    await router.push('/dashboard')
    wrapper = mount(
      { template: '<RouterView />' },
      { attachTo: document.body, global: { plugins: [router] } },
    )
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toContain('Tu sesión no es válida.')
    mocks.getIdentity.mockResolvedValue(identity())
    await wrapper.get('[role="alert"] button').trigger('click')
    await flushPromises()
    expect(wrapper.find('[data-testid="page"]').exists()).toBe(true)
  })
})

describe('paleta de comandos', () => {
  it('opens with Ctrl+K, filters ignoring accents, and goes where you choose', async () => {
    await mountLayout()
    key({ key: 'k', ctrlKey: true })
    await flushPromises()
    const input = body().querySelector<HTMLInputElement>('.palette-input')!
    expect(input).toBeTruthy()
    input.value = 'estadisticas'
    input.dispatchEvent(new Event('input'))
    await flushPromises()
    const options = [...body().querySelectorAll('[role="option"]')].map((o) =>
      o.textContent?.trim(),
    )
    expect(options).toEqual(['Estadísticas'])
    input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true }))
    await flushPromises()
    expect(router.currentRoute.value.path).toBe('/dashboard/statistics')
    expect(body().querySelector('.palette')).toBeNull()
  })

  it('moves with the arrows, offers actions and can start a new movement', async () => {
    await mountLayout()
    const ui = useUiStore()
    key({ key: 'k', metaKey: true })
    await flushPromises()
    const input = body().querySelector<HTMLInputElement>('.palette-input')!
    expect(body().querySelector('[role="option"].is-active')?.textContent).toContain(
      'Nuevo movimiento',
    )
    input.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown', bubbles: true }))
    await flushPromises()
    expect(body().querySelector('[role="option"].is-active')?.textContent).toContain(
      'Anotar varios movimientos',
    )
    input.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowUp', bubbles: true }))
    input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true }))
    await flushPromises()
    expect(ui.sheetOpen).toBe(true)
  })

  it('changes the theme from the palette', async () => {
    await mountLayout()
    key({ key: 'k', ctrlKey: true })
    await flushPromises()
    const input = body().querySelector<HTMLInputElement>('.palette-input')!
    input.value = 'oscuro'
    input.dispatchEvent(new Event('input'))
    await flushPromises()
    input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true }))
    await flushPromises()
    expect(useThemeStore().preference).toBe('dark')
    key({ key: 'k', ctrlKey: true })
    await flushPromises()
    const again = body().querySelector<HTMLInputElement>('.palette-input')!
    again.value = 'bosque'
    again.dispatchEvent(new Event('input'))
    await flushPromises()
    const options = [...body().querySelectorAll('[role="option"]')].map((o) => o.textContent)
    expect(options.some((o) => o?.includes('Tema Bosque'))).toBe(true)
  })

  it('says when nothing matches, and offers the other space only if there are two', async () => {
    await mountLayout()
    key({ key: 'k', ctrlKey: true })
    await flushPromises()
    const input = body().querySelector<HTMLInputElement>('.palette-input')!
    input.value = 'zzzz'
    input.dispatchEvent(new Event('input'))
    await flushPromises()
    expect(body().querySelector('.palette-empty')?.textContent).toContain(
      'No encontramos nada con «zzzz».',
    )
    input.value = 'cambiar'
    input.dispatchEvent(new Event('input'))
    await flushPromises()
    expect(
      [...body().querySelectorAll('[role="option"]')].some((o) =>
        o.textContent?.includes('Cambiar a Respaldo'),
      ),
    ).toBe(true)
    wrapper!.unmount()
    body().innerHTML = ''
    useUiStore().paletteOpen = false
    await mountLayout('/dashboard', identity([owner]))
    key({ key: 'k', ctrlKey: true })
    await flushPromises()
    const single = body().querySelector<HTMLInputElement>('.palette-input')!
    single.value = 'cambiar'
    single.dispatchEvent(new Event('input'))
    await flushPromises()
    expect(
      [...body().querySelectorAll('[role="option"]')].some((o) =>
        o.textContent?.includes('Cambiar a '),
      ),
    ).toBe(false)
  })
})

describe('menú de la cuenta', () => {
  it('separates the account menu from the persistent workspace selector', async () => {
    await mountLayout()
    const trigger = wrapper!.get('.avatar-button')
    expect(trigger.text()).toBe('M')
    await trigger.trigger('keydown', { key: 'Enter' })
    await flushPromises()
    const menu = body().querySelector('[role="menu"]')!
    expect(menu.textContent).toContain('Marvin García')
    expect(menu.textContent).toContain('marvin@example.invalid')
    expect(menu.textContent).not.toContain('Respaldo · USD')
    const radios = [...menu.querySelectorAll<HTMLElement>('[role="menuitemradio"]')]
    expect(radios.map((r) => r.textContent?.trim())).toEqual(['Sistema', 'Claro', 'Oscuro'])
    wrapper!.getComponent(WorkspacePicker).vm.$emit('select', 'two')
    await flushPromises()
    expect(wrapper!.get('[data-testid="page"]').text()).toBe('Respaldo')
    expect(localStorage.getItem('pisto.workspace.u1')).toBe('two')
  })

  it('keeps the header selector and creation available with just one workspace', async () => {
    await mountLayout('/dashboard', identity([owner]))
    await wrapper!.get('.avatar-button').trigger('keydown', { key: 'Enter' })
    await flushPromises()
    expect(body().querySelector('[role="menu"]')!.textContent).not.toContain('Espacio')
    expect(wrapper!.getComponent(WorkspacePicker).props('spaces')).toHaveLength(1)
    expect(wrapper!.get('[aria-label="Espacio activo"]').text()).toContain('Personal')
    await wrapper!.get('.avatar-button').trigger('keydown', { key: 'Escape' })
    await wrapper!.get('[aria-label="Espacio activo"]').trigger('keydown', { key: 'Enter' })
    await flushPromises()
    expect(body().querySelector('.workspace-menu')?.textContent).toContain('Nuevo espacio')
  })
  it('re-reads the profile quietly when the name changes, keeping the space', async () => {
    localStorage.setItem('pisto.workspace.u1', 'two')
    await mountLayout()
    expect(wrapper!.get('.avatar-button').text()).toBe('M')
    mocks.getIdentity.mockResolvedValue({
      ...identity(),
      profile: { id: 'u1', display_name: 'Ana', timezone: 'UTC' },
    })
    useUiStore().notifyProfileChanged()
    await flushPromises()
    expect(wrapper!.get('.avatar-button').text()).toBe('A')
    expect(wrapper!.get('[data-testid="page"]').text()).toBe('Respaldo')
    expect(wrapper!.find('.boot').exists()).toBe(false)
  })
  it('signs the loading screen, and only that one', async () => {
    let answer!: (data: ReturnType<typeof identity>) => void
    await mountLayout('/dashboard', new Promise((resolve) => (answer = resolve)) as never)
    // Al cargar, solo el nombre: la firma completa es para los créditos.
    const sign = wrapper!.get('.boot .marvs-signature img')
    expect(sign.attributes()).toMatchObject({
      alt: 'marvs software',
      src: '/marvs/nombre-claro.svg',
    })
    answer(identity())
    await flushPromises()
    expect(wrapper!.find('[data-testid="page"]').exists()).toBe(true)
    expect(wrapper!.find('.marvs-signature').exists()).toBe(false)
  })

  it('keeps what it shows if the quiet profile refresh fails', async () => {
    await mountLayout()
    mocks.getIdentity.mockRejectedValue(new Error('Sin conexión'))
    useUiStore().notifyProfileChanged()
    await flushPromises()
    expect(wrapper!.get('.avatar-button').text()).toBe('M')
    expect(wrapper!.find('[role="alert"]').exists()).toBe(false)
  })
})
