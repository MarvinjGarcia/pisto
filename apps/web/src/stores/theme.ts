import { defineStore } from 'pinia'
import { ref, watch } from 'vue'
export type ThemePreference = 'light' | 'dark' | 'system'
export const useThemeStore = defineStore('theme', () => {
  const preference = ref<ThemePreference>('system')
  const dark = ref(false)
  let initialized = false
  function initialize() {
    if (initialized) return
    initialized = true
    try {
      const saved = localStorage.getItem('money-manager.theme')
      if (saved === 'light' || saved === 'dark' || saved === 'system') preference.value = saved
    } catch {
      /* Storage can be unavailable in private browsers. */
    }
    const media = window.matchMedia?.('(prefers-color-scheme: dark)')
    const apply = () => {
      dark.value =
        preference.value === 'dark' || (preference.value === 'system' && !!media?.matches)
      document.documentElement.dataset.theme = dark.value ? 'dark' : 'light'
    }
    media?.addEventListener('change', apply)
    watch(
      preference,
      () => {
        try {
          localStorage.setItem('money-manager.theme', preference.value)
        } catch {
          /* Keep in-memory preference. */
        }
        apply()
      },
      { flush: 'sync' },
    )
    apply()
  }
  return { preference, dark, initialize }
})
