import { apiRequest } from './api'
export function exportBackup(workspace: string, signal?: AbortSignal) {
  return apiRequest<Record<string, unknown>>(
    `/workspaces/${encodeURIComponent(workspace)}/imports/export`,
    { signal },
  )
}
export interface BackupAccount {
  id: string
  name: string
  currency: string
  includeInTotal: boolean
  archived: boolean
  expectedMinor: string
  openingMinor: string
}
export interface BackupCategory {
  id: string
  name: string
  kind: 'income' | 'expense'
  archived: boolean
}
export interface BackupMovement {
  id: string
  kind: 'income' | 'expense' | 'transfer' | 'opening_balance'
  accountId: string
  amountMinor: string
  occurredAt: string
  note: string
}
export interface BackupPreview {
  previewId: string
  expiresAt: string
  accounts: BackupAccount[]
  categories: BackupCategory[]
  warnings: string[]
  movementCount: number
  samples: BackupMovement[]
  existingWorkspaceId: string | null
}
export interface ImportResult {
  workspaceId: string
  accounts: number
  categories: number
  movements: number
}
export function previewBackup(
  workspace: string,
  backupBase64: string,
  dateOffset: string,
  signal?: AbortSignal,
) {
  return apiRequest<BackupPreview>(
    `/workspaces/${encodeURIComponent(workspace)}/imports/preview`,
    { method: 'POST', body: JSON.stringify({ backupBase64, dateOffset }), signal },
    true,
  )
}
export function confirmBackup(
  workspace: string,
  previewId: string,
  name: string,
  signal?: AbortSignal,
) {
  return apiRequest<ImportResult>(
    `/workspaces/${encodeURIComponent(workspace)}/imports/confirm`,
    { method: 'POST', body: JSON.stringify({ previewId, name, confirm: true }), signal },
    true,
  )
}
export function fileBase64(file: File): Promise<string> {
  if (file.size > 8 * 1024 * 1024 || !/\.(mmbackup|pisto\.json)$/i.test(file.name))
    return Promise.reject(new Error('Selecciona un archivo .mmbackup o .pisto.json de hasta 8 MB.'))
  return new Promise((resolve, reject) => {
    const reader = new FileReader()
    reader.onload = () => resolve(String(reader.result).split(',')[1] ?? '')
    reader.onerror = () => reject(new Error('No pudimos leer el archivo.'))
    reader.readAsDataURL(file)
  })
}
