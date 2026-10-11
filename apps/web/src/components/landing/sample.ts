// Datos de ejemplo (inventados) con los que la landing dibuja la interfaz real. Nada de esto viene de
// una cuenta de verdad.
import type { Category } from '../../lib/categories'
import type { Movement } from '../../lib/transactions'

const at = (daysAgo = 0) => {
  const day = new Date()
  day.setDate(day.getDate() - daysAgo)
  day.setHours(12, 0, 0, 0)
  return day.toISOString()
}

export const sampleCategory = (
  id: string,
  name: string,
  icon: string,
  color: string,
  kind: Category['kind'] = 'expense',
): Category => ({ id, workspace_id: 'ejemplo', name, kind, icon, color })

export const categories = {
  market: sampleCategory('mercado', 'Mercado', 'shopping-cart', '#d9622b'),
  coffee: sampleCategory('cafe', 'Café', 'coffee', '#2f6fb3'),
  salary: sampleCategory('salario', 'Salario', 'briefcase-business', '#1d7a50', 'income'),
  fuel: sampleCategory('gasolina', 'Gasolina', 'fuel', '#8a5a9b'),
  taxi: sampleCategory('taxi', 'Taxi', 'car-taxi-front', '#2b7c86'),
}

export function sampleMovement(
  id: string,
  category: Category,
  note: string,
  minor: string,
  account: string,
  daysAgo = 0,
  cancelled = false,
): Movement {
  return {
    id,
    kind: category.kind,
    category_id: category.id,
    category_name: category.name,
    occurred_at: at(daysAgo),
    note,
    deleted_at: cancelled ? at(daysAgo) : null,
    entries: [{ account_id: account, account_name: account, currency: 'HNL', amount_minor: minor }],
  }
}
