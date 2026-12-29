// «Por confirmar»: los avisos de los bancos que llegaron por correo y todavía no son movimientos, y las
// llaves con que el script de Gmail los manda. Lo mismo que `inbox_repository.dart` en la app móvil.
import { apiRequest } from './api'
import type { Movement, MovementChanges, MovementKind } from './transactions'

export interface PendingMovement {
  id: string
  provider: string
  kind: MovementKind
  amount_minor: string
  currency: string
  occurred_at: string
  description: string
  /** Últimos 4 dígitos de la tarjeta o cuenta del banco. */
  instrument: string | null
  /** La cuenta que se eligió antes para esa tarjeta. */
  suggested_account_id: string | null
  /** Un movimiento ya anotado que se parece: mismo importe y fecha cercana. */
  duplicate: { id: string; note: string; occurred_at: string } | null
  /** Otro aviso que puede ser del mismo pago (Kash y la tarjeta con que se pagó). */
  related_id: string | null
}
/** Una llave activa: solo se ve su final. */
export interface NoticeKey {
  id: string
  hint: string
  created_at: string
  last_used_at: string | null
}

const providers: Record<string, string> = {
  bac: 'BAC',
  promerica: 'Promerica',
  ficohsa: 'Ficohsa',
  atlantida: 'Atlántida',
  kash: 'Kash',
}
export const providerName = (item: PendingMovement) => providers[item.provider] ?? item.provider
/** «BAC ••7131». */
export const sourceOf = (item: PendingMovement) =>
  item.instrument ? `${providerName(item)} ••${item.instrument}` : providerName(item)

const base = (workspace: string) => `/workspaces/${encodeURIComponent(workspace)}`
const post = <T>(path: string, body?: unknown) =>
  apiRequest<T>(path, {
    method: 'POST',
    body: body === undefined ? undefined : JSON.stringify(body),
  })
const notice = (workspace: string, id: string) =>
  `${base(workspace)}/pending-movements/${encodeURIComponent(id)}`

export async function listPending(workspace: string): Promise<PendingMovement[]> {
  const path = `${base(workspace)}/pending-movements`
  return (await apiRequest<{ items: PendingMovement[] }>(path)).items
}
/**
 * El movimiento se guarda con el mismo identificador del aviso: repetirlo con los mismos datos no lo
 * duplica, así que se puede reintentar tras una respuesta dudosa.
 */
export const confirmPending = (workspace: string, id: string, data: MovementChanges) =>
  post<Movement>(`${notice(workspace, id)}/confirm`, data)
export const discardPending = (workspace: string, id: string) =>
  post<unknown>(`${notice(workspace, id)}/discard`)
/** Deshace «Descartar»: vuelve a quedar por confirmar. */
export const restorePending = (workspace: string, id: string) =>
  post<unknown>(`${notice(workspace, id)}/restore`)

export async function listNoticeKeys(workspace: string): Promise<NoticeKey[]> {
  return (await apiRequest<{ items: NoticeKey[] }>(`${base(workspace)}/notice-keys`)).items
}
/** La llave completa, que no se vuelve a mostrar. */
export async function createNoticeKey(workspace: string): Promise<string> {
  return (await post<{ key: string }>(`${base(workspace)}/notice-keys`)).key
}
export const revokeNoticeKey = (workspace: string, id: string) =>
  post<unknown>(`${base(workspace)}/notice-keys/${encodeURIComponent(id)}/revoke`)
