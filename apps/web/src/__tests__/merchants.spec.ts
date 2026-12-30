import { existsSync, readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { mount } from '@vue/test-utils'
import { describe, expect, it } from 'vitest'
import { commonThings, merchants } from '../assets/merchants.generated'
import CategoryDot from '../components/CategoryDot.vue'
import MovementRow from '../components/MovementRow.vue'
import type { Category } from '../lib/categories'
import { categoryIconCatalog } from '../lib/categoryIcons'
import { merchantOf, merchantOfCategory } from '../lib/merchants'
import type { Movement } from '../lib/transactions'

const { cases } = JSON.parse(
  readFileSync(resolve(process.cwd(), '../../design/merchants/cases.json'), 'utf8'),
) as { cases: Record<string, string | null> }

const category: Category = {
  id: 'food',
  workspace_id: 'ws',
  name: 'Comida',
  kind: 'expense',
  color: '#d9622b',
  icon: 'utensils',
}
const row = (note: string, changes: Partial<Movement> = {}) =>
  mount(MovementRow, {
    props: {
      category,
      movement: {
        id: 'm1',
        kind: 'expense',
        category_id: 'food',
        category_name: 'Comida',
        occurred_at: '2026-12-01T12:00:00Z',
        note,
        deleted_at: null,
        entries: [
          { account_id: 'a', account_name: 'Efectivo', currency: 'HNL', amount_minor: '-1250' },
        ],
        ...changes,
      },
    },
  })

describe('the merchant named by a note', () => {
  it.each(Object.entries(cases))('«%s» → %s', (note, id) => {
    expect(merchantOf(note)?.id ?? null).toBe(id)
  })
  it('each has a logo or an icon of the catalog, never both', () => {
    const known = new Set(categoryIconCatalog.map((icon) => icon.id))
    const all = [...merchants, ...commonThings]
    const wrong = all.filter(({ logo, icon }) => (icon ? !!logo || !known.has(icon) : !logo))
    expect(wrong.map((merchant) => merchant.id)).toEqual([])
    const file = (id: string) => resolve(process.cwd(), `public/merchants/${id}.svg`)
    const missing = merchants.filter(({ id, logo }) => logo && !existsSync(file(id)))
    expect(missing).toEqual([])
  })
})

describe('the mark of a movement', () => {
  it('is the logo of its merchant', () => {
    const wrapper = row('Netflix')
    expect(wrapper.find('.merchant use').attributes('href')).toBe('/merchants/netflix.svg#logo')
    expect(wrapper.findComponent(CategoryDot).exists()).toBe(false)
    expect(wrapper.text()).toContain('Comida') // la categoría se sigue leyendo
  })
  it('is a closer icon on the colour of the category when there is no logo', () => {
    const dot = row("Wendy's").findComponent(CategoryDot)
    expect(dot.props()).toMatchObject({ icon: 'hamburger', color: '#d9622b' })
  })
  it('is the category for any other note, and the symbol for what has none', () => {
    expect(row('Almuerzo').findComponent(CategoryDot).props('icon')).toBe('utensils')
    const transfer = row('Netflix', { kind: 'transfer', category_id: null, category_name: null })
    expect(transfer.find('.merchant').exists()).toBe(false)
    expect(transfer.find('.plain-dot').exists()).toBe(true)
  })
})

describe('a category called like a merchant', () => {
  const amazon = { ...category, id: 'amz', name: 'Amazon', icon: 'tag' }
  const logo = '/merchants/amazon.svg#logo'
  it('carries its logo instead of an initial, in lists and in its movements', () => {
    const dot = mount(CategoryDot, { props: { icon: 'tag', name: 'Amazon' } })
    expect(dot.find('use').attributes('href')).toBe(logo)
    for (const note of ['', 'Silla plegable']) {
      const wrapper = mount(MovementRow, {
        props: { ...row(note).props(), category: amazon },
      })
      expect(wrapper.find('.merchant use').attributes('href')).toBe(logo)
    }
  })
  it('keeps the icon somebody chose, and any other name its initial', () => {
    expect(merchantOfCategory({ ...amazon, icon: 'gift' })).toBeNull()
    expect(merchantOfCategory(undefined)).toBeNull()
    const plain = mount(CategoryDot, { props: { icon: 'tag', name: 'Viajes' } })
    expect(plain.text()).toBe('V')
  })
})
