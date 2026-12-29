import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { computed } from 'vue'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { createMemoryHistory, createRouter } from 'vue-router'
import { ApiError } from '../lib/api'
import SettingsView from '../modules/finance/settings/SettingsView.vue'
import { profileKey, signOutKey } from '../modules/finance/workspace'
import { useConfirmStore } from '../stores/confirm'
import { useThemeStore } from '../stores/theme'
import { useToastStore } from '../stores/toasts'
import { useUiStore } from '../stores/ui'

const mocks = vi.hoisted(() => ({
  request: vi.fn<(...args: unknown[]) => Promise<unknown>>(),
  changePassword: vi.fn<(current: string, next: string) => Promise<void>>(),
  signOutOthers: vi.fn<() => Promise<void>>(),
}))
vi.mock('../lib/api', async (original) => ({
  ...(await original<typeof import('../lib/api')>()),
  apiRequest: mocks.request,
}))
vi.mock('../stores/auth', () => ({ useAuthStore: () => mocks }))

let wrapper: VueWrapper | undefined
const signOut = vi.fn<() => Promise<void>>()
async function render() {
  const router = createRouter({
    history: createMemoryHistory(),
    routes: [{ path: '/', component: SettingsView }],
  })
  await router.push('/')
  const profile = { name: 'Test', email: 'test@example.com', timezone: 'America/New_York' }
  wrapper = mount(
    { template: '<RouterView />' },
    {
      attachTo: document.body,
      global: {
        plugins: [router],
        provide: {
          [profileKey as symbol]: computed(() => profile),
          [signOutKey as symbol]: signOut,
        },
      },
    },
  )
  await flushPromises()
}
const body = () => document.body
const row = (label: string) =>
  wrapper!.findAll('.action-row').find((b) => b.text().includes(label))!
const field = (id: string) => body().querySelector<HTMLInputElement>(`#${id}`)!
async function type(input: HTMLInputElement, value: string) {
  input.value = value
  input.dispatchEvent(new Event('input', { bubbles: true }))
  await flushPromises()
}
async function submit() {
  body().querySelector<HTMLElement>('form [type="submit"]')!.click()
  await flushPromises()
}
const messages = () => useToastStore().toasts.map((t) => t.message)

beforeEach(() => {
  setActivePinia(createPinia())
  vi.resetAllMocks()
  mocks.request.mockResolvedValue({})
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
})

describe('Configuración', () => {
  it('shows who is in, and the creator credits', async () => {
    await render()
    expect(wrapper!.get('.profile-head').text()).toContain('test@example.com')
    expect(row('Nombre y zona horaria').text()).toContain('New York')
    const credit = wrapper!.get('[aria-label="Acerca de Pisto"]')
    expect(credit.text()).toBe('Desarrollado por')
    expect(credit.get('img').attributes('alt')).toBe('marvs software')
    expect(credit.get('img').attributes('src')).toBe('/marvs/principal-claro.svg')
    // Completa, con Bony; sobre el tema oscuro va su otro archivo.
    useThemeStore().dark = true
    await flushPromises()
    expect(credit.get('img').attributes('src')).toBe('/marvs/principal-oscuro.svg')
  })

  it('saves the profile, shows it at once and regroups the days if the zone changed', async () => {
    await render()
    await row('Nombre y zona horaria').trigger('click')
    await flushPromises()
    await type(field('profile-name'), 'Ana')
    const zone = body().querySelector<HTMLInputElement>('input[role="combobox"]')!
    zone.click()
    await type(zone, 'tegucigalpa')
    body().querySelector<HTMLElement>('[role="option"]')!.click()
    await flushPromises()
    await submit()
    expect(mocks.request).toHaveBeenCalledWith('/me/settings', {
      method: 'PATCH',
      body: JSON.stringify({ displayName: 'Ana', timezone: 'America/Tegucigalpa' }),
    })
    expect(wrapper!.get('.profile-head').text()).toContain('Ana')
    expect(row('Nombre y zona horaria').text()).toContain('Tegucigalpa')
    expect(useUiStore().profileVersion).toBe(1)
    expect(useUiStore().dataVersion).toBe(1)
    expect(messages()).toContain('Perfil guardado.')
    expect(field('profile-name')).toBeNull()
  })

  it('needs a name, keeps what was typed when it fails, and asks before leaving it', async () => {
    mocks.request.mockRejectedValueOnce(new ApiError('Zona no válida.', 400))
    await render()
    await row('Nombre y zona horaria').trigger('click')
    await flushPromises()
    await type(field('profile-name'), '  ')
    await submit()
    expect(mocks.request).not.toHaveBeenCalled()
    await type(field('profile-name'), 'Ana')
    await submit()
    expect(body().querySelector('form [role="alert"]')!.textContent).toBe('Zona no válida.')
    expect(field('profile-name').value).toBe('Ana')
    body().querySelector<HTMLElement>('form .btn-ghost')!.click()
    await flushPromises()
    expect(useConfirmStore().state?.title).toBe('¿Salir sin guardar?')
  })

  it('checks the current password before changing it', async () => {
    await render()
    await row('Cambiar contraseña').trigger('click')
    await flushPromises()
    await submit()
    expect(mocks.changePassword).not.toHaveBeenCalled()
    await type(field('current-password'), 'la-de-ahora')
    await type(field('new-password'), 'la-de-ahora')
    await type(field('repeat-password'), 'otra-cosa')
    await submit()
    const errors = [...body().querySelectorAll('.field-error')].map((e) => e.textContent)
    expect(errors).toEqual(['Elige una distinta de la actual.', 'Las contraseñas no coinciden.'])
    await type(field('new-password'), 'una-nueva-1')
    await type(field('repeat-password'), 'una-nueva-1')
    mocks.changePassword.mockRejectedValueOnce({ code: 'invalid_credentials' })
    await submit()
    expect(body().querySelector('form [role="alert"]')!.textContent).toBe(
      'La contraseña actual no es esa.',
    )
    await submit()
    expect(mocks.changePassword).toHaveBeenLastCalledWith('la-de-ahora', 'una-nueva-1')
    expect(messages()).toContain('Contraseña cambiada.')
    expect(field('new-password')).toBeNull()
  })

  it('closes the other sessions only after asking, and signs out from here', async () => {
    await render()
    await row('Cerrar sesión en los demás').trigger('click')
    useConfirmStore().answer(false)
    await flushPromises()
    expect(mocks.signOutOthers).not.toHaveBeenCalled()
    await row('Cerrar sesión en los demás').trigger('click')
    useConfirmStore().answer(true)
    await flushPromises()
    expect(mocks.signOutOthers).toHaveBeenCalledOnce()
    expect(messages()).toContain('Tu cuenta ya solo está abierta en este navegador.')
    await wrapper!.get('.action-row.is-danger').trigger('click')
    expect(signOut).toHaveBeenCalledOnce()
  })

  it('hides balances and amounts separately, and remembers it', async () => {
    await render()
    const [balances, amounts] = wrapper!.findAll<HTMLInputElement>('input[role="switch"]')
    await amounts!.setValue(true)
    expect(localStorage.getItem('pisto.hideAmounts')).toBe('1')
    expect(localStorage.getItem('pisto.hideBalances')).not.toBe('1')
    expect(balances!.element.checked).toBe(false)
    await amounts!.setValue(false)
  })

  describe('Apariencia', () => {
    const radio = (label: string) => wrapper!.get<HTMLInputElement>(`input[aria-label="${label}"]`)
    const seasonNote = () => wrapper!.get('.appearance [role="status"]').text()
    beforeEach(() => {
      vi.useFakeTimers({ toFake: ['Date'], now: new Date(2026, 11, 29, 9) })
      localStorage.clear()
      setActivePinia(createPinia())
      useThemeStore().initialize()
    })
    afterEach(() => {
      vi.useRealTimers()
      localStorage.clear()
      for (const name of ['theme', 'palette', 'season'])
        delete document.documentElement.dataset[name]
    })

    it('changes the theme at once, without saving, and remembers it', async () => {
      await render()
      expect(radio('Tema Papel').element.checked).toBe(true)
      await radio('Tema Bosque').setValue()
      expect(document.documentElement.dataset.palette).toBe('bosque')
      expect(localStorage.getItem('money-manager.palette')).toBe('bosque')
      await radio('Tema Papel').setValue()
      expect(document.documentElement.dataset.palette).toBeUndefined()
      expect(mocks.request).not.toHaveBeenCalled()
    })

    it('says which season it is and until when, and lets you keep one or none', async () => {
      await render()
      expect(radio('Temporada automática').element.checked).toBe(true)
      expect(wrapper!.get('#season-today').text()).toBe('Hoy: Navidad, hasta el 6 de enero')
      expect(seasonNote()).toBe('')
      await radio('Temporada Septiembre patrio').setValue()
      expect(document.documentElement.dataset.season).toBe('patrio')
      expect(wrapper!.get('#season-today').text()).toBe('Cada una en su fecha')
      expect(seasonNote()).toBe('Se queda puesta todo el año.')
      await radio('Sin temporada').setValue()
      expect(document.documentElement.dataset.season).toBeUndefined()
      expect(seasonNote()).toBe('No se pondrá ninguna, ni siquiera en su fecha.')
      expect(localStorage.getItem('money-manager.season')).toBe('none')
    })
  })
})
