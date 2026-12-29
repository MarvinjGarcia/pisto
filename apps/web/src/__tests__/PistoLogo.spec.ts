import { beforeEach, describe, expect, it } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import PistoLogo from '../components/PistoLogo.vue'
import { useThemeStore } from '../stores/theme'

describe('logo de Pisto', () => {
  beforeEach(() => setActivePinia(createPinia()))

  it('dresses the p only where asked and only with a season on', async () => {
    const theme = useThemeStore()
    theme.seasonPreference = 'navidad'
    const plain = mount(PistoLogo)
    const dressed = mount(PistoLogo, { props: { seasonal: true } })
    await import('../assets/brandSeasons.generated')
    await flushPromises()
    expect(plain.find('.logo-season').exists()).toBe(false)
    // En el logotipo la p baja respecto al isotipo, y con ella el accesorio.
    expect(dressed.get('.logo-season').attributes('transform')).toBe('translate(0 112)')
    expect(dressed.findAll('.logo-season path')).toHaveLength(2)
    await dressed.setProps({ mark: 'isotype' })
    expect(dressed.get('.logo-season').attributes('transform')).toBe('translate(0 0)')
    theme.seasonPreference = 'none'
    await flushPromises()
    expect(dressed.find('.logo-season').exists()).toBe(false)
    expect(dressed.classes()).not.toContain('is-dressed')
  })
})
