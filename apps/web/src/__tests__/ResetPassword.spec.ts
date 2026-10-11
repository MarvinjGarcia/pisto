import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { reactive } from 'vue'
import { createMemoryHistory, createRouter } from 'vue-router'
import ResetPasswordView from '../views/ResetPasswordView.vue'
import { useToastStore } from '../stores/toasts'

const auth = vi.hoisted(() => ({
  signedIn: false,
  updatePassword: vi.fn<(password: string) => Promise<void>>(),
}))
const state = reactive(auth)
vi.mock('../stores/auth', () => ({ useAuthStore: () => state }))

let wrapper: VueWrapper | undefined
let router: ReturnType<typeof createRouter>
async function mountView() {
  router = createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/restablecer', component: ResetPasswordView },
      { path: '/dashboard', component: { template: '<div />' } },
      { path: '/login', component: { template: '<div />' } },
    ],
  })
  await router.push('/restablecer')
  wrapper = mount(ResetPasswordView, { attachTo: document.body, global: { plugins: [router] } })
  await flushPromises()
}

beforeEach(() => {
  setActivePinia(createPinia())
  vi.resetAllMocks()
  state.signedIn = true
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
})

describe('Contraseña nueva', () => {
  it('saves the new password, says so and opens the app', async () => {
    auth.updatePassword.mockResolvedValue()
    await mountView()
    expect(wrapper!.get('h1').text()).toBe('Crea una contraseña nueva')
    await wrapper!.get('#new-password').setValue('password123')
    await wrapper!.get('#confirm-password').setValue('password123')
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(auth.updatePassword).toHaveBeenCalledWith('password123')
    expect(useToastStore().toasts.map((t) => t.message)).toContain('Contraseña actualizada.')
    expect(router.currentRoute.value.path).toBe('/dashboard')
  })

  it('checks the length and the confirmation before asking', async () => {
    await mountView()
    await wrapper!.get('#new-password').setValue('corta')
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper!.get('#new-password-error').text()).toBe('Usa al menos 8 caracteres.')
    expect(document.activeElement?.id).toBe('new-password')
    await wrapper!.get('#new-password').setValue('password123')
    await wrapper!.get('#confirm-password').setValue('distinta123')
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper!.get('#confirm-password-error').text()).toBe('Las contraseñas no coinciden.')
    expect(auth.updatePassword).not.toHaveBeenCalled()
  })

  it('keeps the form and explains when the password cannot be saved', async () => {
    auth.updatePassword.mockRejectedValue(new Error('expired'))
    await mountView()
    await wrapper!.get('#new-password').setValue('password123')
    await wrapper!.get('#confirm-password').setValue('password123')
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper!.get('[role="alert"]').text()).toContain('No pudimos guardar la contraseña')
    expect(router.currentRoute.value.path).toBe('/restablecer')
  })

  it('lets the person skip it, since the recovery link already signed them in', async () => {
    await mountView()
    await wrapper!.get('a[href="/dashboard"]').trigger('click')
    await flushPromises()
    expect(router.currentRoute.value.path).toBe('/dashboard')
  })

  it('explains an expired or used link and offers a new one', async () => {
    state.signedIn = false
    await mountView()
    expect(wrapper!.get('h1').text()).toBe('Este enlace ya no sirve')
    expect(wrapper!.find('form').exists()).toBe(false)
    await wrapper!.get('a[href="/login?modo=recuperar"]').trigger('click')
    await flushPromises()
    expect(router.currentRoute.value.fullPath).toBe('/login?modo=recuperar')
  })
})
