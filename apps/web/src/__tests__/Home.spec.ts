import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia } from 'pinia'
import { reactive } from 'vue'
import { createMemoryHistory, createRouter } from 'vue-router'
import { total, wallet } from '../components/landing/sample'
import { categoryIconCatalog } from '../lib/categoryIcons'
import { categoryPalette } from '../lib/categoryPalette'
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
  wrapper = mount(HomeView, {
    attachTo: document.body,
    global: { plugins: [createPinia(), router] },
  })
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
    expect(wrapper!.get('h1').text()).toBe('¿En qué se te va el pisto?')
    const hrefs = wrapper!.findAll('.hero-actions a').map((a) => a.attributes('href'))
    expect(hrefs).toEqual(['/login?modo=registro', '/login'])
    // La moneda mordida va con la pregunta, y no se lee.
    expect(wrapper!.get('h1 .bite-coin').attributes('aria-hidden')).toBe('true')
    expect(wrapper!.findAll('.feature')).toHaveLength(4)
    expect(wrapper!.text()).toContain('Cuánto tienes y dónde lo tienes')
  })

  it('gives every section its own ground, never the same as the one above', async () => {
    await mountHome()
    const grounds = wrapper!.findAll('.landing > *').map((section) => {
      const names = section.classes()
      return names.find((name) => name.startsWith('is-') && name !== 'is-flip') ?? names[0]
    })
    expect(grounds).toEqual([
      'hero',
      'strip',
      'is-green',
      'is-amber',
      'feature',
      'is-blue',
      'extras',
      'closing',
      'landing-foot',
    ])
  })

  it('shows today’s wallet with made-up data that adds up', async () => {
    await mountHome()
    const mock = wrapper!.get('.mock')
    expect(mock.get('.balance-figure').attributes('aria-label')).toBe('Saldo total L 24,380.50')
    expect(mock.get('.month-pill').text()).toContain('Te quedan L 9,900.00 de ')
    expect(mock.findAll('.card-name').map((n) => n.text())).toEqual([
      'Tarjeta',
      'Banco',
      'Efectivo',
    ])
    expect(mock.get('.is-front').text()).toContain('3,240')
    expect(mock.findAll('.movement-row')).toHaveLength(2)
    const sum = [...wallet].reduce((all, account) => all + BigInt(account.balance_minor), 0n)
    expect(sum).toBe(total)
  })

  it('shows the entry sheet already filled when there is no movement', async () => {
    await mountHome()
    const phone = wrapper!.get('.phone')
    expect(phone.get<HTMLInputElement>('.amount-input').element.value).toBe('45')
    expect(phone.get('.tile.is-selected').text()).toBe('Café')
    // Solo las que caben enteras en la pantalla del teléfono.
    expect(phone.findAll('.mini-card')).toHaveLength(2)
    expect(phone.get('.mini-card.is-selected').text()).toContain('Quedan L 3,195.00')
  })

  it('writes down a coffee in four taps and drops it on its card', async () => {
    vi.useFakeTimers()
    vi.stubGlobal('matchMedia', (query: string) => ({ matches: query.includes('min-width') }))
    try {
      await mountHome()
      const phone = wrapper!.get('.phone')
      const amount = phone.get<HTMLInputElement>('.amount-input').element
      expect(amount.value).toBe('')
      expect(phone.find('.tile.is-selected').exists()).toBe(false)
      await vi.advanceTimersByTimeAsync(1800)
      expect(amount.value).toBe('4')
      await vi.advanceTimersByTimeAsync(400)
      expect(amount.value).toBe('45')
      await vi.advanceTimersByTimeAsync(800)
      expect(phone.get('.tile.is-selected').text()).toBe('Café')
      expect(wrapper!.find('.wallet-landing').exists()).toBe(false)
      await vi.advanceTimersByTimeAsync(1000)
      expect(phone.get('.btn-primary').classes()).toContain('is-tapped')
      const mock = wrapper!.get('.mock')
      expect(mock.get('.is-front .wallet-landing').text()).toBe('−L 45.00')
      expect(mock.get('.is-front').text()).toContain('3,195')
      expect(mock.get('.movement-row').text()).toContain('Café')
      // Entra uno y sale otro: la portada no cambia de alto.
      expect(mock.findAll('.movement-row')).toHaveLength(2)
    } finally {
      vi.unstubAllGlobals()
      vi.useRealTimers()
    }
  })

  it('keeps every sample out of reach of the keyboard and of assistive technology', async () => {
    await mountHome()
    const selectors = ['.mock', '.phone', '.feature .shot', '.strip-list', '.hero-scribble']
    for (const selector of [...selectors, '.bite-coin']) {
      const nodes = wrapper!.findAll(selector)
      const hidden = nodes.filter((node) => node.element.closest('[aria-hidden="true"]'))
      expect({ selector, any: nodes.length > 0, shown: nodes.length - hidden.length }).toEqual({
        selector,
        any: true,
        shown: 0,
      })
    }
    expect(wrapper!.findAll('.feature .shot')).toHaveLength(4)
    for (const sample of wrapper!.findAll('.mock, .phone, .shot'))
      expect(sample.attributes('inert')).toBeDefined()
    // Fuera de las muestras solo quedan los enlaces de la página.
    expect(wrapper!.findAll('button').every((b) => !!b.element.closest('[inert]'))).toBe(true)
  })

  it('shows the screens as they are today', async () => {
    await mountHome()
    const [movements, notices, accounts, stats] = wrapper!.findAll('.shot')
    expect(movements!.findAll('.day-group')).toHaveLength(2)
    expect(movements!.text()).toContain('−L 1,295.00')
    // El aviso que sale al guardar, no el de anular: es el café de la lista.
    expect(movements!.get('.toast').text()).toMatch(/^Gasto de L 45\.00 en Efectivo\s*Deshacer$/)
    expect(notices!.findAll('.pending-row')).toHaveLength(3)
    expect(notices!.findAll('.plain-dot.is-missing')).toHaveLength(1)
    expect(notices!.text()).toContain('Confirmar 2 listos')
    expect(accounts!.findAll('.wallet-note h2').map((n) => n.text())).toEqual([
      'Suman a tu total · 3',
      'Aparte, no suman · 2',
    ])
    expect(stats!.findAll('.ranked')).toHaveLength(3)
    expect(stats!.get('.stats-change').text()).toMatch(/^L 2,400\.00 menos que al 20 de /)
  })

  it('waits to move each sample until it is seen', async () => {
    let show: (entries: { isIntersecting: boolean }[]) => void = () => {}
    vi.stubGlobal(
      'IntersectionObserver',
      class {
        constructor(callback: typeof show) {
          show = callback
        }
        observe() {}
        disconnect() {}
      },
    )
    try {
      await mountHome()
      expect(wrapper!.findAll('.shot.is-waiting')).toHaveLength(4)
      show([{ isIntersecting: false }])
      await flushPromises()
      expect(wrapper!.findAll('.shot.is-waiting')).toHaveLength(4)
      show([{ isIntersecting: true }])
      await flushPromises()
      expect(wrapper!.findAll('.shot.is-waiting')).toHaveLength(3)
    } finally {
      vi.unstubAllGlobals()
    }
  })

  it('tells each feature in words, with facts taken from the app', async () => {
    await mountHome()
    expect(wrapper!.findAll('.feature-copy h2').map((h) => h.text())).toEqual([
      'Anota el gasto antes de guardar el vuelto',
      'Las compras con tarjeta llegan solas',
      'Cuánto tienes y dónde lo tienes',
      'Mira si vas gastando más que el mes pasado',
    ])
    expect(wrapper!.findAll('.ticks li')).toHaveLength(10)
    expect(wrapper!.get('.strip-title').text()).toContain(
      `${categoryIconCatalog.length} iconos y ${categoryPalette.length} colores`,
    )
    expect(wrapper!.findAll('.extras dt').map((n) => n.text())).toEqual([
      'Tres temas',
      'Lo personal y lo del negocio',
      'Respaldo',
      '¿Vienes de Money Manager?',
      'Atajo de teclado',
      'En el celular',
    ])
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
