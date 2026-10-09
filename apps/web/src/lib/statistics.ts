import { apiRequest } from './api'
export interface Statistics {
  timezone: string
  from: string
  to: string
  totals: { currency: string; income: string; expense: string; net: string; count: number }[]
  monthly: { month: string; currency: string; income: string; expense: string; net: string }[]
  categories: {
    currency: string
    kind: string
    id: string | null
    name: string
    amount: string
    count: number
  }[]
}
export function getStatistics(
  workspaceId: string,
  filters: { from: string; to: string; accountId?: string; currency?: string },
  signal?: AbortSignal,
) {
  const query = new URLSearchParams()
  for (const [key, value] of Object.entries(filters)) if (value) query.set(key, value)
  return apiRequest<Statistics>(
    `/workspaces/${encodeURIComponent(workspaceId)}/statistics?${query}`,
    { signal },
  )
}
