import { defineStore } from 'pinia'
import { computed, ref, watch } from 'vue'
import { defaultTheme, seasons, themes } from '../assets/themes.generated'
import { activeSeason } from '../lib/seasons'

export type ThemePreference = 'light' | 'dark' | 'system'
/** `auto` sigue el calendario, `none` no pone ninguna y un nombre deja esa puesta todo el año. */
export type SeasonPreference = 'auto' | 'none' | (string & {})

function read(key: string) {
  try {
    return localStorage.getItem(key)
  } catch {
    return null // Hay navegadores privados sin almacenamiento.
  }
}
function write(key: string, value: string) {
  try {
    localStorage.setItem(key, value)
  } catch {
    /* Se conserva solo en esta pestaña. */
  }
}

/**
 * Cómo se ve Pisto en este navegador: el modo (claro u oscuro), el tema (Papel, Grafito, Bosque) y la
 * temporada, que es una capa sobre el tema y solo cambia el color de acción. Se pone con atributos en
 * <html>; los colores están en tokens.generated.css.
 */
export const useThemeStore = defineStore('theme', () => {
  const preference = ref<ThemePreference>('system')
  const palette = ref(defaultTheme)
  const seasonPreference = ref<SeasonPreference>('auto')
  const dark = ref(false)
  const today = ref(new Date())
  const theme = computed(() => themes.find((t) => t.id === palette.value) ?? themes[0]!)
  /** La que toca hoy según el calendario, esté puesta o no. */
  const seasonToday = computed(() => activeSeason(today.value))
  /** La que está puesta. */
  const season = computed(() =>
    seasonPreference.value === 'auto'
      ? seasonToday.value
      : seasons.find((s) => s.id === seasonPreference.value),
  )
  let initialized = false

  function initialize() {
    if (initialized) return
    initialized = true
    const mode = read('money-manager.theme')
    if (mode === 'light' || mode === 'dark' || mode === 'system') preference.value = mode
    const savedPalette = read('money-manager.palette')
    if (themes.some((t) => t.id === savedPalette)) palette.value = savedPalette!
    const savedSeason = read('money-manager.season')
    if (savedSeason === 'none' || seasons.some((s) => s.id === savedSeason))
      seasonPreference.value = savedSeason!

    const media = window.matchMedia?.('(prefers-color-scheme: dark)')
    const apply = () => {
      dark.value =
        preference.value === 'dark' || (preference.value === 'system' && !!media?.matches)
      const { dataset } = document.documentElement
      dataset.theme = dark.value ? 'dark' : 'light'
      if (palette.value === defaultTheme) delete dataset.palette
      else dataset.palette = palette.value
      if (season.value) dataset.season = season.value.id
      else delete dataset.season
      // La barra del navegador del teléfono, del mismo papel que la página.
      const paper = theme.value[dark.value ? 'dark' : 'light'].bg
      for (const meta of document.querySelectorAll<HTMLMetaElement>('meta[name="theme-color"]'))
        meta.content = paper
    }
    media?.addEventListener('change', apply)
    // Una pestaña puede quedar abierta días: al volver a ella se mira la fecha otra vez.
    document.addEventListener('visibilitychange', () => {
      const now = new Date()
      if (!document.hidden && now.toDateString() !== today.value.toDateString()) today.value = now
    })
    watch(preference, (value) => write('money-manager.theme', value), { flush: 'sync' })
    watch(palette, (value) => write('money-manager.palette', value), { flush: 'sync' })
    watch(seasonPreference, (value) => write('money-manager.season', value), { flush: 'sync' })
    watch([preference, palette, season], apply, { flush: 'sync' })
    apply()
  }
  return {
    preference,
    palette,
    seasonPreference,
    dark,
    today,
    theme,
    season,
    seasonToday,
    initialize,
  }
})
