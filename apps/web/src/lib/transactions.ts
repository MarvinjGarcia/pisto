import { apiRequest } from './api'
export type MovementKind = 'income' | 'expense' | 'transfer'
export const movementKinds = {
  expense: 'Gasto',
  income: 'Ingreso',
  transfer: 'Transferencia',
  opening_balance: 'Saldo inicial',
} as const
export interface Movement {
  id: string
  kind: MovementKind | 'opening_balance'
  category_id: string | null
  category_name: string | null
  occurred_at: string
  note: string
  deleted_at: string | null
  entries: { account_id: string; account_name: string; currency: string; amount_minor: string }[]
}
export interface MovementChanges {
  kind: MovementKind
  accountId: string
  categoryId?: string
  destinationAccountId?: string
  amountMinor: string
  occurredAt: string
  note: string
}
export interface MovementFilters {
  kind?: string
  accountId?: string
  categoryId?: string
  from?: string
  to?: string
  includeCancelled?: boolean
  offset?: number
  /** Tamaño de la página (la API acepta hasta 100; por omisión, 25). */
  limit?: number
  /** Texto buscado en la nota, la categoría y la cuenta. */
  q?: string
}
export interface MovementPage {
  items: Movement[]
  total: number
  limit: number
  offset: number
  summary: { currency: string; income_minor: string; expense_minor: string }[]
}
export interface MovementRevision {
  id: string
  action: 'edit' | 'cancel' | 'restore'
  created_at: string
  snapshot: {
    note: string
    occurred_at: string
    entries: { account_id: string; currency: string; amount_minor: string }[]
  }
}
const path = (workspace: string) => `/workspaces/${encodeURIComponent(workspace)}/transactions`
export function listMovements(workspace: string, filters: MovementFilters, signal?: AbortSignal) {
  const query = new URLSearchParams({ limit: '25' })
  for (const [key, value] of Object.entries(filters))
    if (value !== undefined && value !== '') query.set(key, String(value))
  return apiRequest<MovementPage>(`${path(workspace)}?${query}`, { signal })
}
/** Las notas que ya se escribieron en movimientos de ese tipo y categoría, las más usadas primero. */
export async function getNoteSuggestions(
  workspace: string,
  filters: { kind: string; categoryId?: string },
  signal?: AbortSignal,
): Promise<string[]> {
  const query = new URLSearchParams({ kind: filters.kind })
  if (filters.categoryId) query.set('categoryId', filters.categoryId)
  const data = await apiRequest<{ items: { note: string }[] }>(
    `${path(workspace)}/note-suggestions?${query}`,
    { signal },
  )
  return data.items.map((item) => item.note)
}
export function createMovement(
  workspace: string,
  data: MovementChanges & { operationId: string },
  signal?: AbortSignal,
) {
  return apiRequest<Movement>(path(workspace), {
    method: 'POST',
    body: JSON.stringify(data),
    signal,
  })
}
export function updateMovement(
  workspace: string,
  id: string,
  data: MovementChanges,
  signal?: AbortSignal,
) {
  return apiRequest<Movement>(`${path(workspace)}/${encodeURIComponent(id)}`, {
    method: 'PATCH',
    body: JSON.stringify(data),
    signal,
  })
}
export function cancelMovement(workspace: string, id: string, signal?: AbortSignal) {
  return apiRequest<Movement>(`${path(workspace)}/${encodeURIComponent(id)}/cancel`, {
    method: 'POST',
    signal,
  })
}
/** Deshace una anulación: el movimiento vuelve a contar en los saldos (idempotente). */
export function restoreMovement(workspace: string, id: string, signal?: AbortSignal) {
  return apiRequest<Movement>(`${path(workspace)}/${encodeURIComponent(id)}/restore`, {
    method: 'POST',
    signal,
  })
}
export function getMovementRevisions(workspace: string, id: string, signal?: AbortSignal) {
  return apiRequest<MovementRevision[]>(`${path(workspace)}/${encodeURIComponent(id)}/revisions`, {
    signal,
  })
}

export function localDateTime(value: string | Date): string {
  const date = new Date(value)
  const pad = (part: number) => String(part).padStart(2, '0')
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}:${pad(date.getSeconds())}`
}
export function dateBoundary(value: string, nextDay = false): string | undefined {
  if (!value) return undefined
  const date = new Date(`${value}T00:00:00`)
  if (nextDay) date.setDate(date.getDate() + 1)
  if (Number.isNaN(date.getTime())) throw new Error('Revisa el rango de fechas.')
  return date.toISOString()
}
