import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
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

  describe('tema y temporada', () => {
    const root = document.documentElement
    beforeEach(() => {
      delete root.dataset.palette
      delete root.dataset.season
      vi.stubGlobal('matchMedia', () => ({ matches: false, addEventListener: () => undefined }))
      document.head.innerHTML = '<meta name="theme-color" content="#000000">'
    })
    afterEach(() => {
      vi.useRealTimers()
      document.head.innerHTML = ''
    })
    const at = (now: Date) => vi.useFakeTimers({ toFake: ['Date'], now })

    it('starts with Papel and follows the calendar', () => {
      at(new Date(2026, 9, 10))
      useThemeStore().initialize()
      expect(root.dataset.palette).toBeUndefined()
      expect(root.dataset.season).toBeUndefined()
      setActivePinia(createPinia())
      at(new Date(2026, 11, 29))
      useThemeStore().initialize()
      expect(root.dataset.season).toBe('navidad')
    })

    it('restores what was chosen and ignores names it does not know', () => {
      at(new Date(2026, 11, 29))
      localStorage.setItem('money-manager.palette', 'grafito')
      localStorage.setItem('money-manager.season', 'none')
      useThemeStore().initialize()
      expect(root.dataset.palette).toBe('grafito')
      expect(root.dataset.season).toBeUndefined()
      setActivePinia(createPinia())
      localStorage.setItem('money-manager.palette', 'neón')
      localStorage.setItem('money-manager.season', 'carnaval')
      const theme = useThemeStore()
      theme.initialize()
      expect(theme.palette).toBe('papel')
      expect(root.dataset.palette).toBeUndefined()
      expect(root.dataset.season).toBe('navidad')
    })

    it('looks at the date again when you come back to the tab', () => {
      at(new Date(2027, 0, 6, 23))
      useThemeStore().initialize()
      expect(root.dataset.season).toBe('navidad')
      at(new Date(2027, 0, 7, 8))
      document.dispatchEvent(new Event('visibilitychange'))
      expect(root.dataset.season).toBeUndefined()
    })

    it('paints the browser bar with the paper of the theme', () => {
      const theme = useThemeStore()
      theme.initialize()
      const color = () => document.querySelector<HTMLMetaElement>('meta')!.content
      expect(color()).toBe('#F6F3EE')
      theme.preference = 'dark'
      expect(color()).toBe('#16140F')
      theme.palette = 'bosque'
      expect(color()).toBe('#0E1612')
    })
  })
})
