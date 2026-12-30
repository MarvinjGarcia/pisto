import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { beforeEach, describe, expect, it } from 'vitest'
import type { Account } from '../lib/accounts'
import { readAmount } from '../lib/amountInput'
import { parseBatch, understood } from '../lib/batchParser'
import type { Category } from '../lib/categories'
import { CategoryGuess } from '../lib/categoryGuess'
import { suggestCategory, suggestionRules } from '../lib/categorySuggestions'
import { quickRanges, rangeLabel } from '../lib/dateRanges'
import { matchingNotes, mergeNotes, noteSuggestions } from '../lib/noteSuggestions'
import type { Movement } from '../lib/transactions'
import {
  defaultFront,
  flowIn,
  frontAccount,
  payingAccount,
  saveFrontAccount,
  visibleStack,
} from '../lib/wallet'

// Reglas que la web comparte con la app móvil: si una cambia allá, aquí también.

const category = (id: string, name: string, kind: 'income' | 'expense', icon: string | null) =>
  ({ id, workspace_id: 'ws', name, kind, icon, color: null, archived_at: null }) as Category
const past = (note: string, categoryId: string | null, changes: Partial<Movement> = {}) =>
  ({
    id: note,
    kind: 'expense',
    note,
    category_id: categoryId,
    category_name: null,
    occurred_at: '2026-12-01T12:00:00Z',
    deleted_at: null,
    entries: [],
    ...changes,
  }) as Movement

describe('el campo del importe', () => {
  const type = (keys: string) => {
    let text = ''
    let caret = 0
    for (const key of keys) {
      const raw = text.slice(0, caret) + key + text.slice(caret)
      ;({ text, caret } = readAmount(raw, caret + 1, key))
    }
    return text
  }
  it('groups the thousands while typing, with two decimals and nine digits', () => {
    expect(type('1250.5')).toBe('1,250.5')
    expect(type('1250,55')).toBe('1,250.55')
    expect(type('1.2.3')).toBe('1.23')
    expect(type('12.345')).toBe('12.34')
    expect(type('1234567890')).toBe('123,456,789')
    expect(type('007')).toBe('7')
    expect(type('.5')).toBe('0.5')
    expect(type('12a3')).toBe('123')
  })
  it('keeps the caret next to the same digit', () => {
    // «1,250» con el cursor tras el 1: al escribir 9 queda «19,250» y el cursor tras el 9.
    expect(readAmount('19,250', 2, '9')).toEqual({ typed: '19250', text: '19,250', caret: 2 })
    // Borrar el 1 de «1,250.00».
    expect(readAmount(',250.00', 0, null)).toEqual({ typed: '250.00', text: '250.00', caret: 0 })
    expect(readAmount('', 0, null)).toEqual({ typed: '', text: '', caret: 0 })
  })
  it('reads what is pasted: a comma with one or two digits is the decimal', () => {
    expect(readAmount('12,5', 4, '12,5').typed).toBe('12.5')
    expect(readAmount('L 1,250', 7, 'L 1,250').typed).toBe('1250')
    expect(readAmount('1,250.75', 8, '1,250.75').typed).toBe('1250.75')
  })
})

describe('anotar varios: lo que se entiende', () => {
  // Domingo 13 de diciembre de 2026.
  const now = new Date(2026, 11, 13, 18, 30)
  const day = (month: number, date: number, year = 2026) => new Date(year, month - 1, date)

  it('reads amount, note and date in any order', () => {
    const lines = parseBatch(
      [
        '150 almuerzo',
        '800 gasolina ayer',
        'lunes 300 súper',
        '+12000 sueldo 15/11',
        'L 1,250.50 renta',
        'uber 85.5',
        '2 mil ropa',
        '1.5k zapatos',
      ].join('\n'),
      now,
    )
    expect(lines.map((l) => l.amountMinor)).toEqual([
      15000n,
      80000n,
      30000n,
      1200000n,
      125050n,
      8550n,
      200000n,
      150000n,
    ])
    expect(lines.map((l) => l.note).join('|')).toBe(
      'Almuerzo|Gasolina|Súper|Sueldo|Renta|Uber|Ropa|Zapatos',
    )
    expect(lines.map((l) => l.income).indexOf(true)).toBe(3)
    expect(lines.filter((l) => l.income)).toHaveLength(1)
    expect(lines.slice(0, 4).map((l) => l.day)).toEqual([
      day(12, 13),
      day(12, 12),
      day(12, 7), // el lunes pasado
      day(11, 15),
    ])
  })
  it('lets a line with only a date head the lines below it', () => {
    const lines = parseBatch('viernes\n200 cena\n50 café\n12 dic\n90 farmacia\nantier 40 pan', now)
    expect(lines.map((l) => l.day)).toEqual([day(12, 11), day(12, 11), day(12, 12), day(12, 11)])
  })
  it('never puts a date without a year in the future', () => {
    const lines = parseBatch('100 regalo 24/12\n50 x 15 de enero', now)
    expect(lines.map((l) => l.day)).toEqual([day(12, 24, 2025), day(1, 15)])
    expect(lines[1]!.note).toBe('X')
  })
  it('keeps apart the lines without an amount', () => {
    const lines = parseBatch('almuerzo\n\n150 cena\n31/02 20 algo\n0 nada', now)
    expect(lines.filter(understood).map((l) => [l.line, l.note])).toEqual([
      [2, 'Cena'],
      [3, '31/02 algo'],
    ])
    expect(lines.filter((l) => !understood(l)).map((l) => l.source)).toEqual(['almuerzo', '0 nada'])
  })
  it('takes «mar» as the sea unless it stands alone, and a short comma as a decimal', () => {
    const [sea] = parseBatch('mar\n300 viaje al mar', now)
    expect([sea!.note, sea!.day]).toEqual(['Viaje al mar', day(12, 8)])
    expect(parseBatch('12,5 chicle\n1,000 renta', now).map((l) => l.amountMinor)).toEqual([
      1250n,
      100000n,
    ])
  })
})

describe('la categoría que parece por la nota', () => {
  const all = [
    category('food', 'Comida', 'expense', 'utensils'),
    category('transport', 'Transporte', 'expense', 'bus'),
    category('fuel', 'Gasolina', 'expense', 'fuel'),
    category('salary', 'Salario', 'income', 'briefcase-business'),
  ]
  it('goes by the history, then the first word, the name and the theme', () => {
    const guess = new CategoryGuess(all, [
      past('Uber aeropuerto', 'transport'),
      past('Pulpería', 'food'),
    ])
    expect(guess.guess('uber AEROPUERTO', 'expense')).toBe('transport')
    expect(guess.guess('Uber centro', 'expense')).toBe('transport')
    expect(guess.guess('gasolina del carro', 'expense')).toBe('fuel')
    expect(guess.guess('almuerzo', 'expense')).toBe('food')
    expect(guess.guess('pizza', 'expense')).toBe('food') // del mismo grupo
    expect(guess.guess('sueldo', 'income')).toBe('salary')
    expect(guess.guess('sueldo', 'expense')).toBeNull()
    expect(guess.guess('cosas raras', 'expense')).toBeNull()
  })
  it('takes one kind of fast food for another before anything else to eat', () => {
    const fast = category('fast', 'Antojos', 'expense', 'pizza')
    const sweets = category('sweets', 'Gustos', 'expense', 'cake')
    // Aunque «Comida» se use más: el pollo y la hamburguesa van con la pizza; el helado, con el pastel.
    const guess = new CategoryGuess([...all, fast, sweets], [past('Sopa', 'food')])
    const of = (...notes: string[]) => [...new Set(notes.map((n) => guess.guess(n, 'expense')))]
    expect(of('KFC', 'Burger King', "Wendy's", 'Subway', 'Pizza')).toEqual(['fast'])
    expect(of('Helado', 'Donas')).toEqual(['sweets'])
    expect(guess.guess('almuerzo', 'expense')).toBe('food')
  })
  it('learns from what was just saved, and ignores cancelled and archived', () => {
    const guess = new CategoryGuess(
      [...all, { ...category('old', 'Vieja', 'expense', 'star'), archived_at: '2026-01-01' }],
      [past('Zumba', 'food', { deleted_at: '2026-12-02T00:00:00Z' }), past('Zumba', 'old')],
    )
    expect(guess.guess('Zumba', 'expense')).toBeNull()
    guess.learn('expense', 'Zumba', 'transport')
    expect(guess.guess('zumba', 'expense')).toBe('transport')
  })
  it('knows exactly the same words as the mobile app', () => {
    const dart = readFileSync(
      resolve(__dirname, '../../../mobile/lib/features/categories/category_suggestions.dart'),
      'utf8',
    )
    const colors = new Map(
      [...dart.matchAll(/(_\w+) = '(#[0-9a-f]{6})'/g)].map((m) => [m[1]!, m[2]!]),
    )
    const rules = [
      ...dart.matchAll(/_Rule\(\s*\[([^\]]+)\],\s*'([^']+)',\s*(_\w+)(?:,\s*'(\w+)')?,?\s*\)/g),
    ].map((m) => [
      [...m[1]!.matchAll(/'([^']+)'/g)].map((w) => w[1]!.replace('\\$', '$')).join('|'),
      m[2],
      colors.get(m[3]!),
      m[4],
    ])
    expect(rules.length).toBeGreaterThan(50)
    expect(suggestionRules.map(([words, icon, color, kind]) => [words, icon, color, kind])).toEqual(
      rules,
    )
    expect(suggestCategory('Gasolina', 'expense')?.icon).toBe('fuel')
  })
})

describe('las notas de siempre', () => {
  const at = (month: number, date = 1) => new Date(Date.UTC(2026, month - 1, date)).toISOString()
  const note = (text: string, changes: Partial<Movement> = {}) => past(text, 'subs', changes)

  it('puts the most repeated first, then the most recent, each written as the last time', () => {
    const history = [
      note('Disney+', { occurred_at: at(9) }),
      note('netflix', { occurred_at: at(8) }),
      note(' Netflix ', { occurred_at: at(9) }),
      note('Spotify', { occurred_at: at(10) }),
      note('Spotify', { occurred_at: at(7) }),
      note('Max', { occurred_at: at(10, 5) }),
    ]
    expect(noteSuggestions(history, 'expense', 'subs')).toEqual([
      'Spotify',
      'Netflix',
      'Max',
      'Disney+',
    ])
  })
  it('ignores empty, long, cancelled and other categories; transfers need none', () => {
    const history = [
      note('  '),
      note('Una nota que es una frase demasiado larga'),
      note('Fantasma', { deleted_at: at(10) }),
      past('Uber', 'transport'),
      note('Netflix'),
      past('Pago de tarjeta', null, { kind: 'transfer' }),
    ]
    expect(noteSuggestions(history, 'expense', 'subs')).toEqual(['Netflix'])
    expect(noteSuggestions(history, 'expense', null)).toEqual([])
    expect(noteSuggestions(history, 'transfer', null)).toEqual(['Pago de tarjeta'])
  })
  it('keeps in place what was already offered when the server answers', () => {
    expect(mergeNotes(['B', 'A', 'X'], ['a', 'C', 'b'])).toEqual(['B', 'A', 'C'])
    expect(mergeNotes(['B'], undefined)).toEqual(['B'])
  })
  it('narrows them with what is being typed', () => {
    const all = ['Netflix', 'Spotify', 'Café Juan']
    expect(matchingNotes(all, ' ')).toEqual(all)
    expect(matchingNotes(all, 'netflix')).toEqual(all)
    expect(matchingNotes(all, 'cafe')).toEqual(['Café Juan'])
    expect(matchingNotes(all, 'zzz')).toEqual([])
  })
})

describe('los rangos de fechas', () => {
  const now = new Date(2026, 9, 7, 15) // miércoles
  it('offers the usual ones, up to today', () => {
    expect(quickRanges(now).map(({ label, from, to }) => `${label} ${from} ${to}`)).toEqual([
      'Hoy 2026-10-07 2026-10-07',
      'Esta semana 2026-10-05 2026-10-07',
      'Este mes 2026-10-01 2026-10-07',
      'Mes anterior 2026-09-01 2026-09-30',
      '30 días 2026-09-08 2026-10-07',
    ])
  })
  it('names a range by its shortcut, its month or its dates', () => {
    expect(rangeLabel('', '', now)).toBe('Fecha')
    expect(rangeLabel('2026-10-01', '2026-10-07', now)).toBe('Este mes')
    expect(rangeLabel('2026-08-01', '2026-08-31', now)).toBe('Agosto')
    expect(rangeLabel('2025-08-01', '2025-08-31', now)).toBe('Agosto de 2025')
    expect(rangeLabel('2026-08-02', '', now)).toBe('Desde 2 ago')
    expect(rangeLabel('', '2026-08-02', now)).toBe('Hasta 2 ago')
  })
})

describe('la billetera', () => {
  beforeEach(() => localStorage.clear())
  const account = (id: string, balance: string, changes: Partial<Account> = {}): Account => ({
    id,
    workspace_id: 'ws',
    name: id,
    kind: 'bank',
    currency: 'HNL',
    include_in_total: true,
    balance_minor: balance,
    archived_at: null,
    ...changes,
  })
  const cash = account('cash', '100')
  const bank = account('bank', '9007199254740993')
  const almost = account('almost', '9007199254740992')
  const visa = account('visa', '-500', { kind: 'credit' })
  const usd = account('usd', '99999999999999999999', { currency: 'USD' })
  const apart = account('apart', '99999999999999999999', { include_in_total: false })

  it('puts in front the richest that counts, in the currency of the space', () => {
    const old = account('old', '99999999999999999999', { archived_at: '2026-01-01' })
    expect(defaultFront([cash, almost, bank, visa, usd, apart, old], 'HNL')?.id).toBe('bank')
    expect(defaultFront([usd], 'HNL')?.id).toBe('usd')
    expect(defaultFront([old], 'HNL')).toBeUndefined()
  })
  it('pays a card with the last account used, or the richest of its currency', () => {
    expect(payingAccount([cash, bank, visa, usd], visa, 'cash')?.id).toBe('cash')
    expect(payingAccount([cash, bank, visa, usd], visa, 'usd')?.id).toBe('bank')
    expect(payingAccount([visa, usd], visa)).toBeUndefined()
  })
  it('shows up to three behind the one in front, going round', () => {
    const list = [cash, bank, visa, usd, apart]
    expect(visibleStack(list, 3).map((a) => a.id)).toEqual(['bank', 'cash', 'apart', 'usd'])
    expect(visibleStack([cash], 0).map((a) => a.id)).toEqual(['cash'])
  })
  it('reads what came in and went out of one currency', () => {
    const summary = [{ currency: 'HNL', income_minor: '500', expense_minor: '-300' }]
    expect(flowIn(summary, 'HNL')).toEqual({ income: 500n, expense: 300n })
    expect(flowIn(summary, 'USD')).toEqual({ income: 0n, expense: 0n })
  })
  it('remembers the one in front, per space', () => {
    saveFrontAccount('a', 'x')
    expect([frontAccount('a'), frontAccount('b')]).toEqual(['x', ''])
  })
})
