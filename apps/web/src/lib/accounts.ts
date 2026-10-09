import { apiRequest } from './api'

export type AccountKind = 'cash' | 'bank' | 'credit' | 'other'
export type Currency = 'HNL' | 'USD' | 'EUR'
export interface Account {
  id: string
  workspace_id: string
  name: string
  kind: AccountKind
  currency: string
  include_in_total: boolean
  balance_minor: string
}
export interface AccountChanges {
  name: string
  kind: AccountKind
  includeInTotal: boolean
}
export interface NewAccount extends AccountChanges {
  operationId: string
  currency: Currency
  openingBalanceMinor: string
}
export const accountKinds: Record<AccountKind, string> = {
  cash: 'Efectivo',
  bank: 'Cuenta bancaria',
  credit: 'Tarjeta de crédito',
  other: 'Otra',
}
const path = (workspaceId: string) => `/workspaces/${encodeURIComponent(workspaceId)}/accounts`
export function listAccounts(workspaceId: string, signal?: AbortSignal) {
  return apiRequest<Account[]>(path(workspaceId), { signal })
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
