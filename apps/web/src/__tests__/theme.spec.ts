import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { useThemeStore } from '../stores/theme'
describe('application theme', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    localStorage.clear()
    delete document.documentElement.dataset.theme
    vi.stubGlobal('matchMedia', () => ({ matches: true, addEventListener: () => undefined }))
  })
  it('follows system by default and persists explicit changes', () => {
    const theme = useThemeStore()
    theme.initialize()
    expect(theme.dark).toBe(true)
    theme.preference = 'light'
    expect(document.documentElement.dataset.theme).toBe('light')
    expect(localStorage.getItem('money-manager.theme')).toBe('light')
    theme.preference = 'dark'
    expect(document.documentElement.dataset.theme).toBe('dark')
  })
  it('restores a saved preference and handles blocked storage', () => {
    localStorage.setItem('money-manager.theme', 'light')
    const theme = useThemeStore()
    theme.initialize()
    expect(theme.dark).toBe(false)
    vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new Error('blocked')
    })
    expect(() => {
      theme.preference = 'dark'
    }).not.toThrow()
    expect(theme.dark).toBe(true)
    vi.restoreAllMocks()
  })
})
