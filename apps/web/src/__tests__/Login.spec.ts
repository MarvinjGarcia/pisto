import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import LoginView from '../views/LoginView.vue'

const mocks = vi.hoisted(() => ({
  signIn: vi.fn<(email: string, password: string) => Promise<void>>(),
  signUp: vi.fn<(email: string, password: string) => Promise<boolean>>(),
  replace: vi.fn<(path: string) => Promise<void>>(),
}))
vi.mock('../stores/auth', () => ({ useAuthStore: () => mocks }))
vi.mock('vue-router', () => ({ useRouter: () => ({ replace: mocks.replace }) }))

describe('Login', () => {
  beforeEach(() => vi.resetAllMocks())
  it('logs in and opens the private dashboard', async () => {
    const wrapper = mount(LoginView)
    await wrapper.get('#email').setValue('test@example.com')
    await wrapper.get('#password').setValue('password123')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(mocks.signIn).toHaveBeenCalledWith('test@example.com', 'password123')
    expect(mocks.replace).toHaveBeenCalledWith('/dashboard')
  })
  it('keeps rejected credentials outside private routes', async () => {
    mocks.signIn.mockRejectedValue(new Error('invalid'))
    const wrapper = mount(LoginView)
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toContain('No pudimos iniciar sesión')
    expect(mocks.replace).not.toHaveBeenCalled()
  })
  it('asks for email confirmation when signup creates no session', async () => {
    mocks.signUp.mockResolvedValue(false)
    const wrapper = mount(LoginView)
    await wrapper.get('.secondary-button').trigger('click')
    await wrapper.get('#password').setValue('password123')
    await wrapper.get('#confirm-password').setValue('password123')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper.get('[role="status"]').text()).toContain('confirma tu cuenta')
    expect(mocks.replace).not.toHaveBeenCalled()
  })
  it('rejects mismatched confirmation without calling signup', async () => {
    const wrapper = mount(LoginView)
    expect(wrapper.find('#confirm-password').exists()).toBe(false)
    await wrapper.get('.secondary-button').trigger('click')
    await wrapper.get('#password').setValue('password123')
    await wrapper.get('#confirm-password').setValue('different123')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toContain('no coinciden')
    expect(mocks.signUp).not.toHaveBeenCalled()
  })
  it('toggles visibility independently and resets it when changing modes', async () => {
    const wrapper = mount(LoginView)
    await wrapper.get('.secondary-button').trigger('click')
    await wrapper.get('button[aria-controls="password"]').trigger('click')
    expect(wrapper.get('#password').attributes('type')).toBe('text')
    expect(wrapper.get('#confirm-password').attributes('type')).toBe('password')
    await wrapper.get('button[aria-controls="confirm-password"]').trigger('click')
    expect(wrapper.get('#confirm-password').attributes('type')).toBe('text')
    await wrapper.get('button[aria-controls="password"]').trigger('click')
    expect(wrapper.get('#password').attributes('type')).toBe('password')
    await wrapper.get('.secondary-button').trigger('click')
    expect(wrapper.find('#confirm-password').exists()).toBe(false)
    expect(wrapper.get('#password').attributes('type')).toBe('password')
  })
})
