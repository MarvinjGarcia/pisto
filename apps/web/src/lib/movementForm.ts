// Lógica del panel de registro, sin Vue, para poder probarla: orden de categorías por uso,
// lectura de un movimiento existente y fecha del movimiento. Las mismas reglas que la hoja
// de alta rápida de la app móvil.
import type { Category } from './categories'
import { foldText } from './search'
import type { Movement } from './transactions'

export type When = 'today' | 'yesterday' | 'other'

/** Categorías del tipo indicado, las más usadas en los movimientos recientes primero. */
export function rankCategories(
  categories: Category[],
  recent: Movement[],
  kind: string,
): Category[] {
  const counts = new Map<string, number>()
  for (const movement of recent) {
    if (movement.deleted_at || movement.kind !== kind || !movement.category_id) continue
    counts.set(movement.category_id, (counts.get(movement.category_id) ?? 0) + 1)
  }
  return categories
    .filter((category) => category.kind === kind && !category.archived_at)
    .sort(
      (a, b) =>
        (counts.get(b.id) ?? 0) - (counts.get(a.id) ?? 0) ||
        a.name.localeCompare(b.name, 'es', { sensitivity: 'base' }),
    )
}

/** Las categorías que coinciden con lo escrito, sin distinguir mayúsculas ni tildes. */
export function filterCategories(categories: Category[], query: string): Category[] {
  const needle = foldText(query.trim())
  return needle ? categories.filter((c) => foldText(c.name).includes(needle)) : categories
}

type Entry = Movement['entries'][number]

/**
 * Origen y destino de un movimiento: el apunte negativo es el origen; en un ingreso, el
 * único apunte (positivo) es la cuenta. El importe es el del apunte positivo.
 */
export function movementParts(movement: Movement): { source: Entry; target: Entry } {
  const negative = movement.entries.find((entry) => BigInt(entry.amount_minor) < 0n)
  const positive = movement.entries.find((entry) => BigInt(entry.amount_minor) > 0n)
  const first = movement.entries[0]!
  return {
    source: movement.kind === 'income' ? (positive ?? first) : (negative ?? first),
    target: positive ?? first,
  }
}

/** Qué chip de fecha corresponde al día de un movimiento. */
export function whenOf(date: Date, now: Date = new Date()): When {
  const day = new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime()
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate())
  if (day === today.getTime()) return 'today'
  if (day === new Date(today.getFullYear(), today.getMonth(), today.getDate() - 1).getTime())
    return 'yesterday'
  return 'other'
}

/** `YYYY-MM-DD` de una fecha local, el valor de `<input type="date">`. */
export function toDateInput(date: Date): string {
  const pad = (part: number) => String(part).padStart(2, '0')
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`
}

/**
 * Fecha y hora del movimiento. Al crear: ahora mismo o, en otro día, la hora actual. Al corregir
 * ([original]): el día elegido con la hora que ya tenía, para no mover el orden del día.
 */
export function occurredAtFor(
  when: When,
  picked: string,
  original: Date | null,
  now: Date = new Date(),
): Date {
  if (when === 'today' && !original) return now
  let day: Date
  if (when === 'today') day = new Date(now.getFullYear(), now.getMonth(), now.getDate())
  else if (when === 'yesterday')
    day = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1)
  else {
    const [year, month, date] = picked.split('-').map(Number)
    if (!year || !month || !date) throw new Error('Elige una fecha válida.')
    day = new Date(year, month - 1, date)
  }
  const time = original ?? now
  return new Date(
    day.getFullYear(),
    day.getMonth(),
    day.getDate(),
    time.getHours(),
    time.getMinutes(),
    original ? time.getSeconds() : 0,
  )
}
