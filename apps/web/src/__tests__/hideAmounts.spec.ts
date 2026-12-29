import { afterEach, describe, expect, it } from 'vitest'
import { mount } from '@vue/test-utils'
import MovementRow from '../components/MovementRow.vue'
import { useHideBalances } from '../composables/useHideBalances'
import type { Movement } from '../lib/transactions'

const movement = {
  id: 'm',
  kind: 'expense',
  occurred_at: '2026-12-01T18:00:00Z',
  note: 'Almuerzo',
  entries: [{ account_id: 'a', account_name: 'Efectivo', amount_minor: '-12500', currency: 'HNL' }],
} as unknown as Movement
const { amountsHidden, toggleAmounts, hidden } = useHideBalances()

describe('ocultar el importe de cada movimiento', () => {
  afterEach(() => {
    if (amountsHidden.value) toggleAmounts()
  })
  it('covers the amount but not what it was, and leaves the balances alone', async () => {
    const wrapper = mount(MovementRow, { props: { movement } })
    expect(wrapper.text()).toContain('125.00')
    toggleAmounts()
    await wrapper.vm.$nextTick()
    expect(wrapper.html()).not.toContain('125.00')
    expect(wrapper.text()).toContain('••••')
    expect(wrapper.text()).toContain('Almuerzo')
    expect(hidden.value).toBe(false)
    wrapper.unmount()
  })
})
