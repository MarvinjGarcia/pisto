import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { reactive } from 'vue'
import { createMemoryHistory, createRouter } from 'vue-router'
import HomeView from '../views/HomeView.vue'

const state = reactive({ signedIn: false })
vi.mock('../stores/auth', () => ({ useAuthStore: () => state }))

let wrapper: VueWrapper | undefined
async function mountHome() {
  const router = createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/', component: HomeView },
      { path: '/login', component: { template: '<div />' } },
      { path: '/dashboard', component: { template: '<div />' } },
    ],
  })
  await router.push('/')
  wrapper = mount(HomeView, { attachTo: document.body, global: { plugins: [router] } })
  await flushPromises()
}

beforeEach(() => {
  state.signedIn = false
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
})

describe('Landing', () => {
  it('says what Pisto is for and invites to create an account or to enter', async () => {
    await mountHome()
    expect(wrapper!.get('h1').text()).toBe('Sabe a dónde se va tu pisto.')
    const hrefs = wrapper!.findAll('.hero-actions a').map((a) => a.attributes('href'))
    expect(hrefs).toEqual(['/login?modo=registro', '/login'])
    expect(wrapper!.findAll('.feature')).toHaveLength(3)
    expect(wrapper!.text()).toContain('Cada moneda, en su sitio.')
  })

  it('shows the product with made-up data, hidden from assistive technology', async () => {
    await mountHome()
    const mock = wrapper!.get('.mock')
    expect(mock.attributes('aria-hidden')).toBe('true')
    expect(mock.attributes('inert')).toBeDefined()
    expect(mock.findAll('.movement-row')).toHaveLength(3)
    expect(mock.get('.balance-figure').attributes('aria-label')).toBe('Saldo total L 24,380.50')
    // Nada de la maqueta entra en el orden de tabulación.
    expect(wrapper!.get('.hero-copy').text()).not.toContain('Supermercado')
  })

  it('shows the phone, the three screens and the category strip as decoration only', async () => {
    await mountHome()
    const selectors = ['.phone', '.feature .shot', '.strip-list', '.hero-scribble', '.bite-coin']
    // Cada pieza decorativa está oculta a la tecnología de apoyo (ella o un ancestro).
    const hidden = selectors.map((selector) => {
      const nodes = wrapper!.findAll(selector)
      return (
        nodes.length > 0 && nodes.every((node) => !!node.element.closest('[aria-hidden="true"]'))
      )
    })
    expect(hidden).toEqual(selectors.map(() => true))
    expect(wrapper!.findAll('.feature .shot')).toHaveLength(3)
    // Nada de la decoración se puede tabular.
    for (const shot of wrapper!.findAll('.phone, .feature .shot, .mock'))
      expect(shot.attributes('inert')).toBeDefined()
    expect(wrapper!.get('.phone').text()).toContain('Nuevo movimiento')
    expect(wrapper!.get('.phone input').attributes('value')).toBe('125.50')
  })

  it('tells each feature in words, with one heading per feature', async () => {
    await mountHome()
    expect(wrapper!.findAll('.feature-copy h2').map((h) => h.text())).toEqual([
      'Anotar es cuestión de segundos.',
      'Cada moneda, en su sitio.',
      'Tu mes, de un vistazo.',
    ])
    expect(wrapper!.findAll('.ticks li')).toHaveLength(9)
    expect(wrapper!.findAll('.extras dt').map((n) => n.text())).toContain('Ctrl + K')
  })

  it('closes with a call to action and a footer with the way in', async () => {
    await mountHome()
    expect(wrapper!.get('.closing a').attributes('href')).toBe('/login?modo=registro')
    expect(wrapper!.findAll('.landing-foot nav a').map((a) => a.attributes('href'))).toEqual([
      '/login',
      '/login?modo=registro',
    ])
    expect(wrapper!.get('.landing-foot').text()).toContain('Tu pisto, en orden')
  })

  it('offers to open the app to someone who already signed in', async () => {
    state.signedIn = true
    await mountHome()
    const actions = wrapper!.findAll('.hero-actions a')
    expect(actions).toHaveLength(1)
    expect(actions[0]!.attributes('href')).toBe('/dashboard')
    expect(wrapper!.find('.closing').exists()).toBe(false)
    expect(wrapper!.findAll('.landing-foot nav a').map((a) => a.attributes('href'))).toEqual([
      '/dashboard',
    ])
  })
})
