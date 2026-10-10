import { describe, expect, it } from 'vitest'
import {
  filterCategories,
  movementParts,
  occurredAtFor,
  rankCategories,
  toDateInput,
  whenOf,
} from '../lib/movementForm'
import {
  formatNet,
  groupByDay,
  movementAmount,
  movementSubtitle,
  movementTitle,
} from '../lib/movementView'
import type { Category } from '../lib/categories'
import type { Movement } from '../lib/transactions'

const entry = (account: string, minor: string, currency = 'HNL') => ({
  account_id: account,
  account_name: account,
  currency,
  amount_minor: minor,
})
const movement = (changes: Partial<Movement> = {}): Movement => ({
  id: 'm1',
  kind: 'expense',
  category_id: 'food',
  category_name: 'Comida',
  occurred_at: new Date(2026, 9, 9, 12).toISOString(),
  note: 'Almuerzo',
  deleted_at: null,
  entries: [entry('Efectivo', '-1250')],
  ...changes,
})
const category = (id: string, name: string, kind: 'income' | 'expense' = 'expense'): Category => ({
  id,
  workspace_id: 'ws',
  name,
  kind,
  color: null,
  icon: null,
})

describe('how a movement reads in the list', () => {
  it('titles it with the note, then the type or category', () => {
    expect(movementTitle(movement())).toBe('Almuerzo')
    expect(movementTitle(movement({ note: '  ' }))).toBe('Comida')
    expect(movementTitle(movement({ note: '', category_name: null }))).toBe('Sin categoría')
    expect(movementTitle(movement({ kind: 'transfer', note: '' }))).toBe('Transferencia')
    expect(movementTitle(movement({ kind: 'opening_balance' }))).toBe('Saldo inicial')
  })
  it('puts the category on the second line only when the note is the title', () => {
    expect(movementSubtitle(movement())).toBe('Comida · Efectivo')
    expect(movementSubtitle(movement({ note: '' }))).toBe('Efectivo')
    expect(movementSubtitle(movement({ deleted_at: '2026-10-10T00:00:00Z' }))).toBe(
      'Comida · Efectivo · Anulado',
    )
  })
  it('shows a transfer as origin → destination, without sign', () => {
    const transfer = movement({
      kind: 'transfer',
      entries: [entry('Banco', '-600000'), entry('Visa', '600000')],
    })
    expect(movementSubtitle(transfer)).toBe('Banco → Visa')
    expect(movementAmount(transfer)).toBe('L 6,000.00')
  })
  it('signs income and expenses with the symbol of their currency', () => {
    expect(movementAmount(movement())).toBe('−L 12.50')
    expect(
      movementAmount(movement({ kind: 'income', entries: [entry('Banco', '10000', 'USD')] })),
    ).toBe('+$100.00')
    expect(movementAmount(movement({ entries: [] }))).toBe('')
  })
})

describe('days and nets', () => {
  const at = (day: number, hour: number) => new Date(2026, 9, day, hour).toISOString()
  it('groups consecutive movements of the same local day', () => {
    const groups = groupByDay([
      movement({ id: 'a', occurred_at: at(9, 18) }),
      movement({ id: 'b', occurred_at: at(9, 8) }),
      movement({ id: 'c', occurred_at: at(8, 20) }),
    ])
    expect(groups.map((g) => g.items.map((m) => m.id))).toEqual([['a', 'b'], ['c']])
    expect(groups[0]!.day.getDate()).toBe(9)
  })
  it('nets only live income and expenses, per currency', () => {
    const [group] = groupByDay([
      movement({ id: 'a', occurred_at: at(9, 18), entries: [entry('x', '-1000')] }),
      movement({ id: 'b', occurred_at: at(9, 17), kind: 'income', entries: [entry('x', '2500')] }),
      movement({ id: 'c', occurred_at: at(9, 16), entries: [entry('x', '-999')], deleted_at: 'x' }),
      movement({
        id: 'd',
        occurred_at: at(9, 15),
        kind: 'transfer',
        entries: [entry('x', '-500'), entry('y', '500')],
      }),
      movement({ id: 'e', occurred_at: at(9, 14), entries: [entry('u', '-300', 'USD')] }),
    ])
    expect(group!.net).toEqual({ HNL: 1500n, USD: -300n })
    expect(formatNet(group!.net)).toBe('+L 15.00 · −$3.00')
  })
})

describe('category ranking for the quick sheet', () => {
  const categories = [
    category('a', 'Zapatería'),
    category('b', 'Árbol'),
    category('c', 'Comida'),
    category('d', 'Sueldo', 'income'),
    { ...category('e', 'Vieja'), archived_at: '2026-01-01' },
  ]
  it('orders by recent use, then alphabetically, and drops other kinds and archived ones', () => {
    const recent = [
      movement({ category_id: 'c' }),
      movement({ category_id: 'c' }),
      movement({ category_id: 'a' }),
      movement({ category_id: 'b', deleted_at: 'x' }),
    ]
    expect(rankCategories(categories, recent, 'expense').map((c) => c.id)).toEqual(['c', 'a', 'b'])
    expect(rankCategories(categories, [], 'expense').map((c) => c.name)).toEqual([
      'Árbol',
      'Comida',
      'Zapatería',
    ])
    expect(rankCategories(categories, [], 'income').map((c) => c.id)).toEqual(['d'])
  })
  it('searches ignoring case and accents', () => {
    expect(filterCategories(categories, 'ARBOL').map((c) => c.id)).toEqual(['b'])
    expect(filterCategories(categories, '  ').length).toBe(categories.length)
  })
})

describe('reading a movement back into the form', () => {
  it('finds source and target in expenses, incomes and transfers', () => {
    expect(movementParts(movement()).source.account_id).toBe('Efectivo')
    const income = movement({ kind: 'income', entries: [entry('Banco', '10000')] })
    expect(movementParts(income).source.account_id).toBe('Banco')
    const transfer = movement({
      kind: 'transfer',
      entries: [entry('Banco', '-600'), entry('Visa', '600')],
    })
    const { source, target } = movementParts(transfer)
    expect([source.account_id, target.account_id, target.amount_minor]).toEqual([
      'Banco',
      'Visa',
      '600',
    ])
  })
})

describe('the date of a movement', () => {
  const now = new Date(2026, 9, 10, 15, 30)
  it('picks the chip that matches the day', () => {
    expect(whenOf(new Date(2026, 9, 10, 1), now)).toBe('today')
    expect(whenOf(new Date(2026, 9, 9, 23), now)).toBe('yesterday')
    expect(whenOf(new Date(2026, 8, 1), now)).toBe('other')
    expect(toDateInput(new Date(2026, 0, 5))).toBe('2026-01-05')
  })
  it('keeps the current time when creating', () => {
    const date = occurredAtFor('yesterday', '', null, now)
    expect([date.getDate(), date.getHours(), date.getMinutes()]).toEqual([9, 15, 30])
  })
  it('keeps the original time when correcting, and only moves the day', () => {
    const original = new Date(2026, 8, 3, 8, 15, 20)
    const same = occurredAtFor('other', '2026-09-03', original, now)
    expect(same.getTime()).toBe(original.getTime())
    const moved = occurredAtFor('today', '', original, now)
    expect([moved.getDate(), moved.getHours(), moved.getMinutes(), moved.getSeconds()]).toEqual([
      10, 8, 15, 20,
    ])
  })
  it('refuses a missing custom date', () => {
    expect(() => occurredAtFor('other', '', null, now)).toThrow(/fecha/)
  })
})
