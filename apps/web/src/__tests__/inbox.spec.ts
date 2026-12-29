import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import type { Account } from '../lib/accounts'
import type { Category } from '../lib/categories'
import { CategoryGuess } from '../lib/categoryGuess'
import { sourceOf, type PendingMovement } from '../lib/inbox'
import { typedMinor } from '../lib/money'
import {
  changeDraft,
  changesOf,
  draftFor,
  missingOf,
  pendingDays,
  readyItems,
  similarTo,
  type Drafts,
} from '../lib/pendingDraft'
import { useInboxStore } from '../stores/inbox'

const api = vi.hoisted(() => ({
  apiRequest: vi.fn<(path: string, options?: RequestInit) => Promise<unknown>>(),
}))
vi.mock('../lib/api', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/api')>()),
  apiRequest: api.apiRequest,
}))

const notice = (id: string, changes: Partial<PendingMovement> = {}): PendingMovement => ({
  id,
  provider: 'bac',
  kind: 'expense',
  amount_minor: '80000',
  currency: 'HNL',
  occurred_at: new Date(2026, 11, 13, 10, 32, 3).toISOString(),
  description: 'Gasolina Puma',
  instrument: '1234',
  suggested_account_id: null,
  duplicate: null,
  related_id: null,
  ...changes,
})
const accounts = ['bank', 'cash'].map((id) => ({ id, currency: 'HNL' }) as Account)
const category = (id: string, name: string, kind: 'income' | 'expense' = 'expense') =>
  ({ id, name, kind, icon: null, color: null }) as Category
const guess = new CategoryGuess([
  category('fuel', 'Gasolina'),
  category('food', 'Comida'),
  category('pay', 'Salario', 'income'),
])
const start = (items: PendingMovement[]): Drafts =>
  Object.fromEntries(items.map((item) => [item.id, draftFor(item, accounts, guess)]))

describe('lo que Pisto propone para un aviso', () => {
  it('starts with the learned account and the category of the note', () => {
    const item = notice('a', { suggested_account_id: 'bank' })
    const draft = draftFor(item, accounts, guess)
    expect(draft).toMatchObject({ accountId: 'bank', categoryId: 'fuel', guessed: true })
    expect(missingOf(draft)).toBe('')
    expect(changesOf(draft)).toEqual({
      kind: 'expense',
      accountId: 'bank',
      categoryId: 'fuel',
      amountMinor: '80000',
      occurredAt: item.occurred_at,
      note: 'Gasolina Puma',
    })
  })
  it('says what is missing, one thing at a time', () => {
    const items = [
      notice('a', { suggested_account_id: 'archived', description: 'ACME 77' }),
      notice('t', { kind: 'transfer', suggested_account_id: 'bank' }),
    ]
    const drafts = start(items)
    expect(missingOf(drafts.a!)).toBe('Elige la cuenta')
    changeDraft(items[0]!, { accountId: 'cash' }, items, drafts, guess)
    expect(missingOf(drafts.a!)).toBe('Elige la categoría')
    changeDraft(items[0]!, { amount: '0' }, items, drafts, guess)
    expect(missingOf(drafts.a!)).toBe('Escribe el importe')
    expect(missingOf(drafts.t!)).toBe('Elige a qué cuenta va')
    changeDraft(items[1]!, { destinationId: 'cash' }, items, drafts, guess)
    expect(changesOf(drafts.t!)).toMatchObject({ accountId: 'bank', destinationAccountId: 'cash' })
    expect(changesOf(drafts.t!)).not.toHaveProperty('categoryId')
    // La misma cuenta no puede ser las dos: el destino se vuelve a pedir.
    changeDraft(items[1]!, { accountId: 'cash' }, items, drafts, guess)
    expect(missingOf(drafts.t!)).toBe('Elige a qué cuenta va')
  })
  it('proposes again when the kind or the note change, never over a chosen category', () => {
    const items = [notice('a', { description: 'ACME 77' })]
    const drafts = start(items)
    changeDraft(items[0]!, { note: 'comida del lunes' }, items, drafts, guess)
    expect(drafts.a).toMatchObject({ categoryId: 'food', guessed: true })
    changeDraft(items[0]!, { categoryId: 'fuel' }, items, drafts, guess)
    changeDraft(items[0]!, { note: 'comida' }, items, drafts, guess)
    expect(drafts.a).toMatchObject({ categoryId: 'fuel', guessed: false })
    changeDraft(items[0]!, { kind: 'income', note: 'salario' }, items, drafts, guess)
    expect(drafts.a).toMatchObject({ categoryId: 'pay', guessed: true })
  })
})

describe('lo que se elige en uno sirve para los demás', () => {
  it('fills the account of the same card, and follows a change of mind', () => {
    const items = [
      notice('a'),
      notice('b'),
      notice('own', { suggested_account_id: 'bank' }),
      notice('card', { instrument: '9999' }),
      notice('bank', { provider: 'ficohsa' }),
      notice('usd', { currency: 'USD' }),
    ]
    const drafts = start(items)
    changeDraft(items[0]!, { accountId: 'cash' }, items, drafts, guess)
    expect(items.map((item) => drafts[item.id]!.accountId)).toEqual([
      'cash',
      'cash',
      'bank',
      '',
      '',
      '',
    ])
    changeDraft(items[0]!, { accountId: 'bank' }, items, drafts, guess)
    expect(drafts.b!.accountId).toBe('bank')
    // La que ya se eligió a mano se respeta.
    changeDraft(items[1]!, { accountId: 'cash' }, items, drafts, guess)
    changeDraft(items[0]!, { accountId: 'bank' }, items, drafts, guess)
    expect(drafts.b!.accountId).toBe('cash')
  })
  it('does not share the account of a notice without a card', () => {
    const items = [notice('a', { instrument: null }), notice('b', { instrument: null })]
    const drafts = start(items)
    changeDraft(items[0]!, { accountId: 'cash' }, items, drafts, guess)
    expect(drafts.b!.accountId).toBe('')
  })
  it('fills the category of the same note', () => {
    const items = [
      notice('a', { description: 'ACME 77' }),
      notice('b', { description: ' acme 77' }),
      notice('c', { description: 'Otra' }),
    ]
    const drafts = start(items)
    changeDraft(items[0]!, { categoryId: 'food' }, items, drafts, guess)
    expect(drafts.b).toMatchObject({ categoryId: 'food', guessed: true })
    expect(drafts.c!.categoryId).toBe('')
  })
})

describe('la lista', () => {
  it('confirms at once only the complete ones that do not look like another', () => {
    const ok = { suggested_account_id: 'bank' }
    const items = [
      notice('a', ok),
      notice('b'),
      notice('c', { ...ok, duplicate: { id: 'm', note: 'Súper', occurred_at: '2026-12-13' } }),
      notice('d', { ...ok, related_id: 'a' }),
      notice('e', { ...ok, related_id: 'gone' }),
    ]
    expect(readyItems(items, start(items)).map((item) => item.id)).toEqual(['a', 'e'])
  })
  it('groups by the day of the draft, newest first', () => {
    const items = [
      notice('a', { occurred_at: new Date(2026, 11, 12, 9).toISOString() }),
      notice('b'),
      notice('c', { occurred_at: new Date(2026, 11, 13, 8).toISOString() }),
    ]
    const drafts = start(items)
    const ids = () => pendingDays(items, drafts).map((day) => day.items.map((item) => item.id))
    expect(ids()).toEqual([['b', 'c'], ['a']])
    drafts.a!.occurred = new Date(2026, 11, 14)
    expect(ids()).toEqual([['a'], ['b', 'c']])
  })
  it('names the bank with its card and the movement it looks like', () => {
    expect(sourceOf(notice('a'))).toBe('BAC ••1234')
    expect(sourceOf(notice('a', { provider: 'atlantida', instrument: null }))).toBe('Atlántida')
    const at = new Date(2026, 11, 12, 9).toISOString()
    expect(similarTo({ id: 'm', note: 'Café ', occurred_at: at })).toMatch(/^«Café» del sáb 12 dic/)
    expect(similarTo({ id: 'm', note: '', occurred_at: at })).toMatch(
      /^un movimiento del sáb 12 dic/,
    )
  })
  it('reads the amount as it is typed', () => {
    expect(['1250.', '12.5', '', '0', '.'].map(typedMinor)).toEqual([
      125000n,
      1250n,
      null,
      null,
      null,
    ])
  })
})

describe('los avisos que comparten el menú, la Billetera y la pantalla', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    api.apiRequest.mockReset()
  })
  it('asks once for everyone and empties when the space changes', async () => {
    api.apiRequest.mockResolvedValue({ items: [notice('a'), notice('b')] })
    const inbox = useInboxStore()
    await Promise.all([inbox.refresh('ws'), inbox.refresh('ws')])
    expect(api.apiRequest).toHaveBeenCalledTimes(1)
    expect(inbox.count).toBe(2)
    const other = inbox.refresh('other')
    expect(inbox.items).toBeNull()
    await other
    await inbox.refresh('')
    expect(inbox.count).toBe(0)
  })
  it('does not bring back a confirmed one with an older answer', async () => {
    let answer!: (value: unknown) => void
    api.apiRequest.mockResolvedValueOnce({ items: [notice('a'), notice('b')] })
    const inbox = useInboxStore()
    await inbox.refresh('ws')
    api.apiRequest.mockReturnValueOnce(new Promise((resolve) => (answer = resolve)))
    const late = inbox.refresh('ws')
    inbox.remove('a')
    answer({ items: [notice('a'), notice('b')] })
    await late
    expect(inbox.items!.map((item) => item.id)).toEqual(['b'])
    inbox.putBack('ws', notice('a'), 0)
    expect(inbox.items!.map((item) => item.id)).toEqual(['a', 'b'])
    inbox.putBack('other', notice('z'), 0)
    expect(inbox.count).toBe(2)
  })
})
