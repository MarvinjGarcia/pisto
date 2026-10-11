import { beforeEach, describe, expect, it, vi } from 'vitest'
import { mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import ThemeControl from '../components/ThemeControl.vue'
import { useThemeStore } from '../stores/theme'

describe('selector de tema de la cabecera pública', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    localStorage.clear()
    delete document.documentElement.dataset.theme
    vi.stubGlobal('matchMedia', () => ({ matches: false, addEventListener: () => undefined }))
  })

  it('is a single icon button, not a list', () => {
    const wrapper = mount(ThemeControl)
    expect(wrapper.find('select').exists()).toBe(false)
    expect(wrapper.get('button').attributes('type')).toBe('button')
    expect(wrapper.get('button').attributes('aria-label')).toBe('Cambiar al tema oscuro')
    expect(wrapper.get('button').attributes('title')).toBe('Cambiar al tema oscuro')
    expect(wrapper.find('svg').exists()).toBe(true)
  })

  it('switches between light and dark, and remembers the choice', async () => {
    const wrapper = mount(ThemeControl)
    const theme = useThemeStore()
    await wrapper.get('button').trigger('click')
    expect(theme.preference).toBe('dark')
    expect(document.documentElement.dataset.theme).toBe('dark')
    expect(localStorage.getItem('money-manager.theme')).toBe('dark')
    expect(wrapper.get('button').attributes('aria-label')).toBe('Cambiar al tema claro')
    await wrapper.get('button').trigger('click')
    expect(theme.preference).toBe('light')
    expect(document.documentElement.dataset.theme).toBe('light')
  })

  it('leaves the system theme when pressed, according to what is showing', async () => {
    vi.stubGlobal('matchMedia', () => ({ matches: true, addEventListener: () => undefined }))
    const wrapper = mount(ThemeControl)
    expect(wrapper.get('button').attributes('aria-label')).toBe('Cambiar al tema claro')
    await wrapper.get('button').trigger('click')
    expect(useThemeStore().preference).toBe('light')
  })
})
