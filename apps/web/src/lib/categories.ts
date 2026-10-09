import { apiRequest } from './api'

export type CategoryKind = 'income' | 'expense'
export const categoryIcons = {
  tag: 'General',
  'shopping-cart': 'Compras',
  utensils: 'Comida',
  car: 'Transporte',
  house: 'Hogar',
  heart: 'Salud',
  'briefcase-business': 'Trabajo',
  banknote: 'Dinero',
  gift: 'Regalos',
  wallet: 'Cartera',
} as const
export type CategoryIconName = keyof typeof categoryIcons
export interface Category {
  id: string
  workspace_id: string
  name: string
  kind: CategoryKind
  color: string | null
  icon: string | null
  archived_at?: string | null
}
export interface CategoryChanges {
  name: string
  color: string
  icon: CategoryIconName
}
export interface NewCategory extends CategoryChanges {
  operationId: string
  kind: CategoryKind
}
const path = (workspace: string) => `/workspaces/${encodeURIComponent(workspace)}/categories`
export function listCategories(
  workspace: string,
  signal?: AbortSignal,
  status: 'active' | 'archived' | 'all' = 'active',
) {
  return apiRequest<Category[]>(`${path(workspace)}?status=${status}`, { signal })
}
export function setCategoryArchived(
  workspace: string,
  id: string,
  archived: boolean,
  signal?: AbortSignal,
) {
  return apiRequest<Category>(`${path(workspace)}/${encodeURIComponent(id)}/archive`, {
    method: 'PATCH',
    body: JSON.stringify({ archived }),
    signal,
  })
}
export function createCategory(workspace: string, data: NewCategory, signal?: AbortSignal) {
  return apiRequest<Category>(path(workspace), {
    method: 'POST',
    body: JSON.stringify(data),
    signal,
  })
}
export function updateCategory(
  workspace: string,
  id: string,
  data: CategoryChanges,
  signal?: AbortSignal,
) {
  return apiRequest<Category>(`${path(workspace)}/${encodeURIComponent(id)}`, {
    method: 'PATCH',
    body: JSON.stringify(data),
    signal,
  })
}
