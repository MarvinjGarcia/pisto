// Lo que se decide de un aviso del banco antes de confirmarlo, sin Vue para poder probarlo. Las mismas
// reglas que la app móvil (`pending_screen.dart`).
import type { Account } from './accounts'
import type { CategoryGuess } from './categoryGuess'
import { formatWeekday, startOfDay } from './format'
import type { PendingMovement } from './inbox'
import { typedFromMinor, typedMinor } from './money'
import { noteKey } from './noteSuggestions'
import type { MovementChanges, MovementKind } from './transactions'

export interface PendingDraft {
  kind: MovementKind
  /** Como se teclea, sin comas: «1250.5». */
  amount: string
  occurred: Date
  note: string
  accountId: string
  destinationId: string
  categoryId: string
  /** La categoría la puso Pisto: va marcada «sugerida» hasta que la persona elija. */
  guessed: boolean
  /** La cuenta llegó de otro aviso de la misma tarjeta: si allá se cambia, aquí también. */
  shared: boolean
}
export type Drafts = Record<string, PendingDraft>
type Guess = Pick<CategoryGuess, 'guess'>

/** La categoría que parece por la nota, si la persona no ha elegido una. */
function propose(draft: PendingDraft, guess: Guess) {
  if (draft.kind === 'transfer' || (draft.categoryId && !draft.guessed)) return
  const id = guess.guess(draft.note, draft.kind)
  if (!id) return
  draft.categoryId = id
  draft.guessed = true
}

/** Empieza con lo que Pisto sugiere: la cuenta aprendida de la tarjeta y la categoría de la nota. */
export function draftFor(item: PendingMovement, accounts: Account[], guess: Guess): PendingDraft {
  const draft: PendingDraft = {
    kind: item.kind,
    amount: typedFromMinor(BigInt(item.amount_minor)),
    occurred: new Date(item.occurred_at),
    note: item.description,
    accountId: accounts.find((a) => a.id === item.suggested_account_id)?.id ?? '',
    destinationId: '',
    categoryId: '',
    guessed: false,
    shared: false,
  }
  propose(draft, guess)
  return draft
}

/** Qué falta para poder confirmarlo; vacío si está listo. */
export function missingOf(draft: PendingDraft): string {
  if (typedMinor(draft.amount) === null) return 'Escribe el importe'
  if (!draft.accountId) return 'Elige la cuenta'
  if (draft.kind === 'transfer') return draft.destinationId ? '' : 'Elige a qué cuenta va'
  return draft.categoryId ? '' : 'Elige la categoría'
}

/** Puede ser el mismo pago que otro aviso que sigue en la lista. */
export const isRelated = (item: PendingMovement, items: PendingMovement[]) =>
  !!item.related_id && items.some((other) => other.id === item.related_id)

/** Los que se pueden confirmar de una vez: completos y sin parecerse a algo ya anotado. */
export const readyItems = (items: PendingMovement[], drafts: Drafts) =>
  items.filter(
    (item) =>
      drafts[item.id] && !missingOf(drafts[item.id]!) && !item.duplicate && !isRelated(item, items),
  )

/**
 * Aplica un cambio a un aviso. Lo que se elige sirve también para los demás que lo esperan: la cuenta,
 * para los de la misma tarjeta; la categoría, para los que dicen lo mismo.
 */
export function changeDraft(
  item: PendingMovement,
  patch: Partial<PendingDraft>,
  items: PendingMovement[],
  drafts: Drafts,
  guess: Guess,
) {
  const draft = drafts[item.id]!
  const before = { ...draft }
  Object.assign(draft, patch)
  if (patch.categoryId) draft.guessed = false
  if (patch.accountId) draft.shared = false
  if (draft.kind !== before.kind) Object.assign(draft, { categoryId: '', guessed: false })
  if (draft.kind !== 'transfer' || draft.destinationId === draft.accountId) draft.destinationId = ''
  if (draft.kind !== before.kind || draft.note !== before.note) propose(draft, guess)

  for (const other of items) {
    const target = drafts[other.id]
    if (!target || other.id === item.id) continue
    if (
      patch.accountId &&
      item.instrument &&
      (!target.accountId || target.shared) &&
      other.provider === item.provider &&
      other.instrument === item.instrument &&
      other.currency === item.currency
    ) {
      target.accountId = patch.accountId
      target.shared = true
      if (target.destinationId === target.accountId) target.destinationId = ''
    }
    if (
      patch.categoryId &&
      target.kind === draft.kind &&
      (!target.categoryId || target.guessed) &&
      noteKey(target.note) === noteKey(draft.note)
    ) {
      target.categoryId = patch.categoryId
      target.guessed = true
    }
  }
}

/** El movimiento que se guarda. */
export const changesOf = (draft: PendingDraft): MovementChanges => ({
  kind: draft.kind,
  accountId: draft.accountId,
  ...(draft.kind === 'transfer'
    ? { destinationAccountId: draft.destinationId }
    : { categoryId: draft.categoryId }),
  amountMinor: typedMinor(draft.amount)!.toString(),
  occurredAt: draft.occurred.toISOString(),
  note: draft.note.trim(),
})

/** Por día, los más recientes primero; dentro de un día, en el orden recibido. */
export function pendingDays(items: PendingMovement[], drafts: Drafts) {
  const days = new Map<number, PendingMovement[]>()
  for (const item of items) {
    const key = startOfDay(drafts[item.id]!.occurred).getTime()
    days.set(key, [...(days.get(key) ?? []), item])
  }
  return [...days]
    .sort(([a], [b]) => b - a)
    .map(([key, list]) => ({ day: new Date(key), items: list }))
}

/** «“Café” del sáb 12 dic»: el movimiento ya anotado que se parece al aviso. */
export function similarTo(duplicate: NonNullable<PendingMovement['duplicate']>): string {
  const note = duplicate.note.trim()
  return `${note ? `«${note}»` : 'un movimiento'} del ${formatWeekday(new Date(duplicate.occurred_at))}`
}
