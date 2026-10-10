import { describe, it, expect } from 'vitest'

import { mount } from '@vue/test-utils'
import { createMemoryHistory, createRouter } from 'vue-router'
import { createPinia } from 'pinia'
import App from '../App.vue'

describe('App', () => {
  it('renders the product name', async () => {
    const router = createRouter({
      history: createMemoryHistory(),
      routes: [{ path: '/', component: { template: '<div>Inicio</div>' } }],
    })
    router.push('/')
    await router.isReady()

    const wrapper = mount(App, {
      global: { plugins: [createPinia(), router] },
    })

    // El nombre se ve como el logotipo, accesible como «Pisto».
    expect(wrapper.find('header svg[role="img"]').attributes('aria-label')).toBe('Pisto')
    expect(wrapper.text()).not.toContain('Money Manager')
  })
})
