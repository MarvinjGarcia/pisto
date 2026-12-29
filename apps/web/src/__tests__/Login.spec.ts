import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { createMemoryHistory, createRouter } from 'vue-router'
import LoginView from '../views/LoginView.vue'

const mocks = vi.hoisted(() => ({
  signIn: vi.fn<(email: string, password: string) => Promise<void>>(),
  signUp: vi.fn<(email: string, password: string) => Promise<boolean>>(),
  sendPasswordReset: vi.fn<(email: string) => Promise<void>>(),
}))
vi.mock('../stores/auth', () => ({ useAuthStore: () => mocks }))

let wrapper: VueWrapper | undefined
let router: ReturnType<typeof createRouter>
async function mountLogin(url = '/login') {
  router = createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/login', component: LoginView },
      { path: '/dashboard', component: { template: '<div />' } },
    ],
  })
  await router.push(url)
  wrapper = mount(LoginView, { attachTo: document.body, global: { plugins: [router] } })
  await flushPromises()
  return wrapper
}
const link = (label: string) => wrapper!.findAll('.link-button').find((b) => b.text() === label)!
const fill = async (email = 'test@example.com', password = 'password123') => {
  await wrapper!.get('#email').setValue(email)
  if (password) await wrapper!.get('#password').setValue(password)
}

describe('Acceso', () => {
  beforeEach(() => {
    vi.resetAllMocks()
    setActivePinia(createPinia())
  })
  afterEach(() => {
    wrapper?.unmount()
    wrapper = undefined
    document.body.innerHTML = ''
  })

  it('logs in and opens the private dashboard', async () => {
    await mountLogin()
    expect(wrapper!.get('h1').text()).toBe('Inicia sesión')
    expect(wrapper!.get('.auth-tagline').text()).toBe('Tu pisto, en orden')
    await fill()
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(mocks.signIn).toHaveBeenCalledWith('test@example.com', 'password123')
    expect(router.currentRoute.value.path).toBe('/dashboard')
  })

  it('keeps rejected credentials outside private routes', async () => {
    mocks.signIn.mockRejectedValue(new Error('invalid'))
    await mountLogin()
    await fill()
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper!.get('[role="alert"]').text()).toContain('No pudimos iniciar sesión')
    expect(router.currentRoute.value.path).toBe('/login')
    expect(wrapper!.get('button[type="submit"]').attributes('disabled')).toBeUndefined()
  })

  it('explains what is missing next to each field, without calling the server', async () => {
    await mountLogin()
    await fill('no-es-un-correo', '')
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper!.get('#email-error').text()).toBe('Escribe un correo válido.')
    expect(wrapper!.get('#email').attributes('aria-invalid')).toBe('true')
    expect(wrapper!.get('#email').attributes('aria-describedby')).toBe('email-error')
    expect(wrapper!.get('#password-error').text()).toBe('Escribe tu contraseña.')
    expect(document.activeElement?.id).toBe('email')
    expect(mocks.signIn).not.toHaveBeenCalled()
    // El error de un campo se va en cuanto se corrige.
    await wrapper!.get('#email').setValue('test@example.com')
    expect(wrapper!.find('#email-error').exists()).toBe(false)
  })

  it('shows the busy state and blocks a second submit', async () => {
    let finish: () => void = () => {}
    mocks.signIn.mockReturnValue(new Promise<void>((resolve) => (finish = resolve)))
    await mountLogin()
    await fill()
    await wrapper!.get('form').trigger('submit')
    expect(wrapper!.get('button[type="submit"]').text()).toBe('Ingresando…')
    expect(wrapper!.get('button[type="submit"]').attributes('disabled')).toBeDefined()
    await wrapper!.get('form').trigger('submit')
    expect(mocks.signIn).toHaveBeenCalledTimes(1)
    finish()
    await flushPromises()
  })

  it('creates an account, and asks to confirm the email when there is no session yet', async () => {
    mocks.signUp.mockResolvedValue(false)
    await mountLogin()
    await link('Crear una cuenta').trigger('click')
    expect(wrapper!.get('h1').text()).toBe('Crea tu cuenta')
    await fill()
    await wrapper!.get('#confirm-password').setValue('password123')
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(mocks.signUp).toHaveBeenCalledWith('test@example.com', 'password123')
    // Vuelve a «Inicia sesión» con el aviso, para entrar cuando confirme.
    expect(wrapper!.get('h1').text()).toBe('Inicia sesión')
    expect(wrapper!.get('[role="status"]').text()).toContain('confirma tu cuenta')
    expect(router.currentRoute.value.path).toBe('/login')
  })

  it('opens straight into the dashboard when sign-up already has a session', async () => {
    mocks.signUp.mockResolvedValue(true)
    await mountLogin('/login?modo=registro')
    expect(wrapper!.get('h1').text()).toBe('Crea tu cuenta')
    await fill()
    await wrapper!.get('#confirm-password').setValue('password123')
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(router.currentRoute.value.path).toBe('/dashboard')
  })

  it('validates the length and the confirmation when registering', async () => {
    await mountLogin('/login?modo=registro')
    expect(wrapper!.get('#password-hint').text()).toBe('Usa al menos 8 caracteres.')
    await fill('test@example.com', 'corta')
    await wrapper!.get('#confirm-password').setValue('otra')
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper!.get('#password-error').text()).toBe('Usa al menos 8 caracteres.')
    expect(wrapper!.get('#confirm-password-error').text()).toBe('Las contraseñas no coinciden.')
    await wrapper!.get('#password').setValue('password123')
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper!.get('#confirm-password-error').text()).toBe('Las contraseñas no coinciden.')
    expect(mocks.signUp).not.toHaveBeenCalled()
  })

  it('toggles visibility independently and resets it when changing modes', async () => {
    await mountLogin('/login?modo=registro')
    await wrapper!.get('button[aria-controls="password"]').trigger('click')
    expect(wrapper!.get('#password').attributes('type')).toBe('text')
    expect(wrapper!.get('#confirm-password').attributes('type')).toBe('password')
    await wrapper!.get('button[aria-controls="confirm-password"]').trigger('click')
    expect(wrapper!.get('#confirm-password').attributes('type')).toBe('text')
    await wrapper!.get('button[aria-controls="password"]').trigger('click')
    expect(wrapper!.get('#password').attributes('type')).toBe('password')
    await link('Iniciar sesión').trigger('click')
    expect(wrapper!.find('#confirm-password').exists()).toBe(false)
    expect(wrapper!.get('#password').attributes('type')).toBe('password')
  })

  it('recovers the password with the same answer whether the email exists or not', async () => {
    mocks.sendPasswordReset.mockResolvedValue()
    await mountLogin()
    await fill('test@example.com', '')
    await link('¿Olvidaste tu contraseña?').trigger('click')
    expect(wrapper!.get('h1').text()).toBe('Recupera tu contraseña')
    expect(wrapper!.find('#password').exists()).toBe(false)
    expect(wrapper!.get('#email').element).toHaveProperty('value', 'test@example.com')
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(mocks.sendPasswordReset).toHaveBeenCalledWith('test@example.com')
    expect(wrapper!.get('[role="status"]').text()).toContain('Si ese correo tiene una cuenta')
    await link('Volver a iniciar sesión').trigger('click')
    expect(wrapper!.get('h1').text()).toBe('Inicia sesión')
  })

  it('reports that the recovery link could not be sent', async () => {
    mocks.sendPasswordReset.mockRejectedValue(new Error('limit'))
    await mountLogin('/login?modo=recuperar')
    await fill('test@example.com', '')
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper!.get('[role="alert"]').text()).toContain('No pudimos enviar el enlace')
    expect(wrapper!.find('[role="status"]').exists()).toBe(false)
  })
})
