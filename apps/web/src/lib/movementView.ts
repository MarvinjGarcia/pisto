// Cómo se ve un movimiento en la lista: título, segunda línea, importe y agrupación por día.
// Las mismas reglas que la app móvil (`movement_row.dart`, `movement_groups.dart`).
import { formatAmount } from './money'
import { startOfDay } from './format'
import type { Movement } from './transactions'

/** Título de una fila: la nota si existe; si no, la categoría o el tipo. */
export function movementTitle(movement: Movement): string {
  if (movement.kind === 'opening_balance') return 'Saldo inicial'
  const note = movement.note.trim()
  if (note) return note
  if (movement.kind === 'transfer') return 'Transferencia'
  return movement.category_name ?? 'Sin categoría'
}

type Entry = Movement['entries'][number]
const negative = (entry: Entry) => BigInt(entry.amount_minor) < 0n

/** De qué cuenta sale y a cuál va una transferencia. */
export function transferEnds(movement: Movement): { from: Entry; to: Entry } | null {
  const entries = movement.entries
  if (movement.kind !== 'transfer' || entries.length < 2) return null
  return {
    from: entries.find(negative) ?? entries[0]!,
    to: entries.find((e) => !negative(e)) ?? entries[entries.length - 1]!,
  }
}

/**
 * Segunda línea: la categoría, si el título es la nota; en una transferencia, el recorrido
 * «origen → destino». La cuenta va aparte, bajo el importe (`movementAccount`).
 */
export function movementSubtitle(movement: Movement): string {
  const ends = transferEnds(movement)
  if (ends) return `${ends.from.account_name} → ${ends.to.account_name}`
  return [
    movement.note.trim() && movement.kind !== 'opening_balance' ? movement.category_name : null,
    movement.deleted_at ? 'Anulado' : null,
  ]
    .filter(Boolean)
    .join(' · ')
}

/** La cuenta de un movimiento que solo toca una; en una transferencia ya se dice en su recorrido. */
export const movementAccount = (movement: Movement): Entry | undefined =>
  transferEnds(movement) ? undefined : movement.entries[0]

/**
 * Un ajuste de saldo: lo crea el servidor al corregir el saldo de una cuenta, como un ingreso o gasto
 * sin categoría con esta nota. No hay otra marca que lo distinga.
 */
export const isBalanceAdjustment = (movement: Movement) =>
  (movement.kind === 'income' || movement.kind === 'expense') &&
  !movement.category_id &&
  movement.note.trim() === 'Ajuste de saldo'

/** Importe de una fila, con signo en ingresos y gastos; sin signo en una transferencia. */
export function movementAmount(movement: Movement): string {
  const entries = movement.entries
  if (!entries.length) return ''
  if (movement.kind === 'transfer') {
    const entry = entries.find((e) => BigInt(e.amount_minor) >= 0n) ?? entries[0]!
    const value = BigInt(entry.amount_minor)
    return formatAmount(value < 0n ? -value : value, entry.currency)
  }
  const entry = entries[0]!
  return formatAmount(entry.amount_minor, entry.currency, { signed: true })
}

/** Movimientos de un mismo día (en la zona del navegador), en el orden recibido. */
export interface DayGroup {
  day: Date
  items: Movement[]
  /** Neto de ingresos y gastos activos del día, por moneda (sin transferencias ni aperturas). */
  net: Record<string, bigint>
  /** Cuántos suman en ese neto: con uno solo repetiría su importe y no se dice. */
  counted: number
}
const counts = (movement: Movement) =>
  !movement.deleted_at && (movement.kind === 'income' || movement.kind === 'expense')

function netOf(movements: Movement[]): Record<string, bigint> {
  const net: Record<string, bigint> = {}
  for (const movement of movements.filter(counts))
    for (const entry of movement.entries)
      net[entry.currency] = (net[entry.currency] ?? 0n) + BigInt(entry.amount_minor)
  return net
}

export function groupByDay(movements: Movement[]): DayGroup[] {
  const groups: DayGroup[] = []
  for (const movement of movements) {
    const day = startOfDay(new Date(movement.occurred_at))
    const last = groups[groups.length - 1]
    const group = last && last.day.getTime() === day.getTime() ? last : undefined
    if (group) group.items.push(movement)
    else groups.push({ day, items: [movement], net: {}, counted: 0 })
  }
  for (const group of groups) {
    group.net = netOf(group.items)
    group.counted = group.items.filter(counts).length
  }
  return groups
}

/** Los ajustes de saldo de un mismo día, en una sola fila que se abre. */
export interface AdjustmentGroup {
  id: string
  items: Movement[]
  net: Record<string, bigint>
  /** «4 cuentas», o «3 ajustes» si alguna se ajustó más de una vez. */
  caption: string
}
export type DayEntry = { movement: Movement } | { adjustments: AdjustmentGroup }

/**
 * Lo que se dibuja de un día: sus movimientos en orden, con los ajustes de saldo (si hay varios)
 * juntos donde estaba el primero. Los anulados no se juntan: van tachados y por su cuenta.
 */
export function dayEntries(items: Movement[]): DayEntry[] {
  const joins = (m: Movement) => !m.deleted_at && isBalanceAdjustment(m)
  const adjustments = items.filter(joins)
  if (adjustments.length < 2) return items.map((movement) => ({ movement }))
  const accounts = new Set(adjustments.flatMap((m) => m.entries.map((e) => e.account_id)))
  const joined: AdjustmentGroup = {
    id: adjustments[0]!.id,
    items: adjustments,
    net: netOf(adjustments),
    caption:
      accounts.size === adjustments.length
        ? `${adjustments.length} cuentas`
        : `${adjustments.length} ajustes`,
  }
  return items.flatMap<DayEntry>((movement) =>
    !joins(movement)
      ? [{ movement }]
      : movement === adjustments[0]
        ? [{ adjustments: joined }]
        : [],
  )
}

/** «−L 814.00 · $12.00»: el neto de un día en todas sus monedas. */
export function formatNet(net: Record<string, bigint>): string {
  return Object.entries(net)
    .map(([currency, value]) => formatAmount(value, currency, { signed: true }))
    .join(' · ')
}
