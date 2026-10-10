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

/**
 * Segunda línea: categoría (si el título es la nota) y cuenta; en una transferencia, el
 * recorrido «origen → destino».
 */
export function movementSubtitle(movement: Movement): string {
  const entries = movement.entries
  if (movement.kind === 'transfer' && entries.length > 1) {
    const from = entries.find((e) => BigInt(e.amount_minor) < 0n) ?? entries[0]!
    const to = entries.find((e) => BigInt(e.amount_minor) >= 0n) ?? entries[entries.length - 1]!
    return `${from.account_name} → ${to.account_name}`
  }
  const note = movement.note.trim()
  return [
    note && movement.category_name ? movement.category_name : null,
    entries[0]?.account_name,
    movement.deleted_at ? 'Anulado' : null,
  ]
    .filter(Boolean)
    .join(' · ')
}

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
}

export function groupByDay(movements: Movement[]): DayGroup[] {
  const groups: DayGroup[] = []
  for (const movement of movements) {
    const day = startOfDay(new Date(movement.occurred_at))
    const last = groups[groups.length - 1]
    const group = last && last.day.getTime() === day.getTime() ? last : undefined
    if (group) group.items.push(movement)
    else groups.push({ day, items: [movement], net: {} })
  }
  for (const group of groups)
    for (const movement of group.items) {
      if (movement.deleted_at) continue
      if (movement.kind !== 'income' && movement.kind !== 'expense') continue
      for (const entry of movement.entries)
        group.net[entry.currency] = (group.net[entry.currency] ?? 0n) + BigInt(entry.amount_minor)
    }
  return groups
}

/** «−L 814.00 · $12.00»: el neto de un día en todas sus monedas. */
export function formatNet(net: Record<string, bigint>): string {
  return Object.entries(net)
    .map(([currency, value]) => formatAmount(value, currency, { signed: true }))
    .join(' · ')
}
