import { apiRequest } from './api'

export type AccountKind = 'cash' | 'bank' | 'cooperative' | 'credit' | 'other'
export type Currency = 'HNL' | 'USD' | 'EUR'
export interface Account {
  id: string
  workspace_id: string
  name: string
  kind: AccountKind
  currency: string
  color?: string | null
  icon?: string | null
  /** El fondo de su tarjeta («topo», «waves»…); una API anterior no lo envía. */
  card_design?: string | null
  include_in_total: boolean
  balance_minor: string
  archived_at?: string | null
}
export interface AccountChanges {
  name: string
  kind: AccountKind
  /** Sin ellos, los que ya tenía. */
  color?: string
  icon?: string
  cardDesign?: string
  includeInTotal: boolean
  balanceMinor?: string
  expectedBalanceMinor?: string
  adjustmentOperationId?: string
}
export interface NewAccount extends AccountChanges {
  operationId: string
  currency: Currency
  openingBalanceMinor: string
}
export const accountKinds: Record<AccountKind, string> = {
  cash: 'Efectivo',
  bank: 'Cuenta bancaria',
  cooperative: 'Cooperativa',
  credit: 'Tarjeta de crédito',
  other: 'Otra',
}
const path = (workspaceId: string) => `/workspaces/${encodeURIComponent(workspaceId)}/accounts`
export function listAccounts(
  workspaceId: string,
  signal?: AbortSignal,
  status: 'active' | 'archived' | 'all' = 'active',
) {
  return apiRequest<Account[]>(`${path(workspaceId)}?status=${status}`, { signal })
}
export function setAccountArchived(
  workspaceId: string,
  id: string,
  archived: boolean,
  signal?: AbortSignal,
) {
  return apiRequest<Account>(`${path(workspaceId)}/${encodeURIComponent(id)}/archive`, {
    method: 'PATCH',
    body: JSON.stringify({ archived }),
    signal,
  })
}
export function createAccount(workspaceId: string, data: NewAccount, signal?: AbortSignal) {
  return apiRequest<Account>(path(workspaceId), {
    method: 'POST',
    body: JSON.stringify(data),
    signal,
  })
}
export function updateAccount(
  workspaceId: string,
  accountId: string,
  data: AccountChanges,
  signal?: AbortSignal,
) {
  return apiRequest<Account>(`${path(workspaceId)}/${encodeURIComponent(accountId)}`, {
    method: 'PATCH',
    body: JSON.stringify(data),
    signal,
  })
}
