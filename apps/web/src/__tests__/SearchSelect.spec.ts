import { afterEach, describe, expect, it } from 'vitest'
import { mount, type VueWrapper } from '@vue/test-utils'
import { ref } from 'vue'
import SearchSelect from '../components/ui/SearchSelect.vue'
import type { PickerOption } from '../lib/pickerOptions'
import { foldText } from '../lib/search'

const option = (value: string, label: string, detail = ''): PickerOption => ({
  value,
  label,
  detail,
  display: `${value} · ${label}`,
  search: foldText(`${value} ${label} ${detail}`),
})
const options = [
  option('HNL', 'Lempira', 'Honduras'),
  option('USD', 'Dólar', 'Estados Unidos'),
  option('EUR', 'Euro', 'Europa'),
]

let wrapper: VueWrapper | undefined
function render(initial = 'HNL', disabled = false) {
  const value = ref(initial)
  wrapper = mount(
    {
      components: { SearchSelect },
      setup: () => ({ value, options, disabled }),
      template:
        '<SearchSelect v-model="value" label="Moneda" :options="options" :disabled="disabled" hint="Ayuda" />',
    },
    { attachTo: document.body },
  )
  return { value, input: wrapper.get('input'), list: wrapper.get('[role="listbox"]') }
}
const visible = () =>
  wrapper!.get('[role="listbox"]').attributes('style')?.includes('display: none') !== true
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
})

describe('SearchSelect', () => {
  it('shows the chosen option and exposes the combobox roles', () => {
    const { input } = render('USD')
    expect((input.element as HTMLInputElement).value).toBe('USD · Dólar')
    expect(input.attributes('role')).toBe('combobox')
    expect(input.attributes('aria-expanded')).toBe('false')
    expect(wrapper!.findAll('[role="option"]')).toHaveLength(3)
    expect(wrapper!.get('label').text()).toBe('Moneda')
    expect(wrapper!.text()).toContain('Ayuda')
  })

  it('opens on click, filters while typing and chooses with the mouse', async () => {
    const { value, input } = render()
    await input.trigger('click')
    expect(input.attributes('aria-expanded')).toBe('true')
    expect(visible()).toBe(true)
    await input.setValue('dolar')
    expect(wrapper!.findAll('[role="option"]').map((o) => o.text())).toEqual([
      'DólarEstados Unidos',
    ])
    await wrapper!.get('[role="option"]').trigger('click')
    expect(value.value).toBe('USD')
    expect((input.element as HTMLInputElement).value).toBe('USD · Dólar')
    expect(input.attributes('aria-expanded')).toBe('false')
  })

  it('moves with the arrows, wraps, and chooses with Enter', async () => {
    const { value, input } = render()
    await input.trigger('keydown', { key: 'ArrowDown' })
    expect(input.attributes('aria-expanded')).toBe('true')
    const active = () =>
      wrapper!.findAll('[role="option"]').findIndex((o) => o.classes().includes('is-active'))
    expect(active()).toBe(0)
    await input.trigger('keydown', { key: 'ArrowDown' })
    await input.trigger('keydown', { key: 'ArrowDown' })
    expect(active()).toBe(2)
    expect(input.attributes('aria-activedescendant')).toBe(
      wrapper!.findAll('[role="option"]')[2]!.attributes('id'),
    )
    await input.trigger('keydown', { key: 'ArrowDown' })
    expect(active()).toBe(0)
    await input.trigger('keydown', { key: 'End' })
    await input.trigger('keydown', { key: 'Enter' })
    expect(value.value).toBe('EUR')
  })

  it('Escape closes it and puts the current value back, without choosing', async () => {
    const { value, input } = render()
    await input.trigger('click')
    await input.setValue('eur')
    await input.trigger('keydown', { key: 'Escape' })
    expect(input.attributes('aria-expanded')).toBe('false')
    expect((input.element as HTMLInputElement).value).toBe('HNL · Lempira')
    expect(value.value).toBe('HNL')
  })

  it('tells when nothing matches and does not choose anything on Enter', async () => {
    const { value, input } = render()
    await input.trigger('click')
    await input.setValue('zzz')
    expect(wrapper!.text()).toContain('No hay resultados para «zzz».')
    await input.trigger('keydown', { key: 'Enter' })
    expect(value.value).toBe('HNL')
  })

  it('does not open when disabled', async () => {
    const { input } = render('HNL', true)
    await input.trigger('click')
    expect(input.attributes('aria-expanded')).toBe('false')
    expect(input.attributes('disabled')).toBeDefined()
  })
})
