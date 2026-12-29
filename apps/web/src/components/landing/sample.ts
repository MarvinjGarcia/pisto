// Datos de ejemplo (inventados) con los que la landing dibuja la interfaz real. Nada de esto viene de
// una cuenta de verdad. Las cifras cuadran entre muestras: lo que queda del mes, el total y sus cuentas.
import type { Account } from '../../lib/accounts'
import type { Category } from '../../lib/categories'
import type { Movement } from '../../lib/transactions'

export const daysAgo = (days = 0) => {
  const day = new Date()
  day.setDate(day.getDate() - days)
  day.setHours(12, 0, 0, 0)
  return day
}

const category = (
  id: string,
  name: string,
  icon: string,
  color: string,
  kind: Category['kind'] = 'expense',
): Category => ({ id, workspace_id: 'ejemplo', name, kind, icon, color })

/** Las de gasto, como las ordena Registrar: las más usadas primero. */
export const expenses = [
  category('market', 'Mercado', 'shopping-cart', '#d9622b'),
  category('coffee', 'Café', 'coffee', '#8a5a32'),
  category('taxi', 'Taxi', 'car-taxi-front', '#2b7c86'),
  category('fuel', 'Gasolina', 'fuel', '#8a5a9b'),
  category('home', 'Hogar', 'house', '#2f6fb3'),
  category('health', 'Salud', 'heart', '#c2456b'),
  category('internet', 'Internet', 'wifi', '#3c7a7a'),
  category('gifts', 'Regalos', 'gift', '#a9507f'),
  category('school', 'Escuela', 'graduation-cap', '#6366f1'),
  category('pets', 'Mascotas', 'paw-print', '#6c8e23'),
  category('film', 'Cine', 'film', '#5b6e86'),
  category('pizza', 'Pizza', 'pizza', '#8a6a1f'),
]
export const categories = new Map(
  [...expenses, category('salary', 'Salario', 'briefcase-business', '#1d7a50', 'income')].map(
    (item) => [item.id, item],
  ),
)

const account = (
  id: string,
  name: string,
  kind: Account['kind'],
  balance_minor: string,
  more: Partial<Account> = {},
): Account => ({
  id,
  workspace_id: 'ejemplo',
  name,
  kind,
  currency: 'HNL',
  include_in_total: true,
  balance_minor,
  ...more,
})
/** Las que suman al total en lempiras: L 24,380.50. */
export const wallet = [
  account('card', 'Tarjeta', 'credit', '-79500', { card_design: 'diagonal' }),
  account('bank', 'Banco', 'bank', '2193550', { card_design: 'waves' }),
  account('cash', 'Efectivo', 'cash', '324000', { card_design: 'topo' }),
]
export const total = 2438050n
export const apart = [
  account('dollars', 'Ahorros', 'cooperative', '120000', { currency: 'USD', card_design: 'rings' }),
  account('petty', 'Caja chica', 'cash', '90000', {
    include_in_total: false,
    color: '#b5532e',
    card_design: 'dots',
  }),
]
export const accounts = new Map([...wallet, ...apart].map((item) => [item.id, item]))

export function sampleMovement(
  categoryId: string,
  note: string,
  minor: string,
  accountId: string,
  days = 0,
): Movement {
  const { kind, name } = categories.get(categoryId)!
  return {
    id: `${categoryId}-${days}`,
    kind,
    category_id: categoryId,
    category_name: name,
    occurred_at: daysAgo(days).toISOString(),
    note,
    deleted_at: null,
    entries: [
      {
        account_id: accountId,
        account_name: accounts.get(accountId)!.name,
        currency: 'HNL',
        amount_minor: minor,
      },
    ],
  }
}
