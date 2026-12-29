// Los movimientos de un respaldo como hoja de cálculo (CSV), con las mismas columnas y reglas que la app
// (`movements_sheet.dart`).
import { movementKinds } from './transactions'

/** Lo que se usa de un respaldo de Pisto. */
export interface PistoBackup {
  format: string
  version: number
  accounts: { id: string; name: string }[]
  categories: { id: string; name: string }[]
  movements: {
    id: string
    kind: keyof typeof movementKinds
    categoryId?: string | null
    occurredAt: string
    deletedAt?: string | null
    note?: string | null
    entries: { accountId: string; amountMinor: string; currency: string }[]
  }[]
}

const two = (value: number) => String(value).padStart(2, '0')
export const isoDay = (at: Date) =>
  `${at.getFullYear()}-${two(at.getMonth() + 1)}-${two(at.getDate())}`

/** «-1250.50»: un número de verdad, sin símbolo ni separador de miles. */
function amount(minor: bigint): string {
  const cents = minor < 0n ? -minor : minor
  return `${minor < 0n ? '-' : ''}${cents / 100n}.${two(Number(cents % 100n))}`
}
/**
 * Un texto escrito por una persona. Excel ejecuta como fórmula lo que empieza por «=», «+», «-» o «@»: con
 * un apóstrofo delante lo deja como texto.
 */
function cell(value = ''): string {
  const safe = /^[=+\-@\t\r]/.test(value) ? `'${value}` : value
  return /[",\r\n]/.test(safe) ? `"${safe.replace(/"/g, '""')}"` : safe
}

/**
 * Una fila por cuenta que se mueve: una transferencia son dos (sale de una y entra en la otra), y así la
 * suma de «Importe» de una cuenta da su saldo. Los anulados no van: no cuentan. Lleva la marca de UTF-8 al
 * principio, sin la que Excel rompe los acentos.
 */
export function movementsSheet({ accounts, categories, movements }: PistoBackup): string {
  const names = new Map([...accounts, ...categories].map((item) => [item.id, item.name]))
  const rows = movements
    .filter((movement) => !movement.deletedAt)
    .map((movement) => ({ movement, at: new Date(movement.occurredAt) }))
    .sort((a, b) => +a.at - +b.at || (a.movement.id < b.movement.id ? -1 : 1))
    .flatMap(({ movement, at }) =>
      // Primero, de dónde sale.
      [...movement.entries]
        .sort((a, b) => (BigInt(a.amountMinor) < BigInt(b.amountMinor) ? -1 : 1))
        .map((entry) => {
          const other = movement.entries.find((e) => e.accountId !== entry.accountId)
          return [
            isoDay(at),
            `${two(at.getHours())}:${two(at.getMinutes())}`,
            movementKinds[movement.kind] ?? 'Movimiento',
            cell(names.get(entry.accountId)),
            cell(names.get(movement.categoryId ?? '')),
            amount(BigInt(entry.amountMinor)),
            entry.currency,
            cell(other && names.get(other.accountId)),
            cell(movement.note ?? ''),
          ]
        }),
    )
  const head = 'Fecha,Hora,Tipo,Cuenta,Categoría,Importe,Moneda,Otra cuenta,Nota'.split(',')
  return `\uFEFF${[head, ...rows].map((row) => `${row.join(',')}\r\n`).join('')}`
}
