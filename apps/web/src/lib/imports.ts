import { ApiError, apiRequest } from './api'
import { formatTime } from './format'
import type { PistoBackup } from './movementsSheet'

export function exportBackup(workspace: string, signal?: AbortSignal) {
  return apiRequest<PistoBackup>(`/workspaces/${encodeURIComponent(workspace)}/imports/export`, {
    signal,
  })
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
  cancelled?: boolean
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
export const maxBackupBytes = 8 * 1024 * 1024
export const isNative = (file: File) => /\.pisto\.json$/i.test(file.name)
export const isBackup = (file: File) =>
  file.size > 0 && file.size <= maxBackupBytes && /\.(mmbackup|pisto\.json)$/i.test(file.name)

/** Cómo se llamaba el espacio al guardar la copia; solo lo dicen las de Pisto. */
export async function spaceNameIn(file: File): Promise<string> {
  if (!isNative(file)) return ''
  try {
    const name: unknown = JSON.parse(await file.text())?.workspace?.name
    return typeof name === 'string' ? name.trim() : ''
  } catch {
    return '' // Si no se entiende, lo dirá quien lo analiza.
  }
}

const path = (workspace: string, action: string) =>
  `/workspaces/${encodeURIComponent(workspace)}/imports/${action}`

/**
 * Las revisiones que el servidor sigue guardando: quince minutos, y solo dos por persona. Volver a mirar el
 * mismo archivo usa la que ya se tiene en vez de gastar otra. Se cuenta desde que llegó, no con la hora del
 * servidor: con el reloj de aquí adelantado parecería caducada siempre.
 */
interface Kept {
  workspace: string
  offset: string
  file: File
  preview: BackupPreview
  until: number
}
let kept: Kept[] = []
const same = (a: File, b: File) =>
  a === b || (a.name === b.name && a.size === b.size && a.lastModified === b.lastModified)

/** Qué trae el archivo. No guarda nada. */
export async function reviewBackup(
  workspace: string,
  file: File,
  zone: string,
): Promise<BackupPreview> {
  const offset = isNative(file) ? '+00:00' : zone
  kept = kept.filter((item) => item.until > Date.now())
  const known = kept.find(
    (item) => item.workspace === workspace && item.offset === offset && same(item.file, file),
  )
  if (known) return known.preview
  try {
    const preview = await apiRequest<BackupPreview>(
      path(workspace, 'preview'),
      {
        method: 'POST',
        body: JSON.stringify({ backupBase64: await fileBase64(file), dateOffset: offset }),
      },
      true,
    )
    // Medio minuto de margen: si va justo, se pide otra.
    kept.push({ workspace, offset, file, preview, until: Date.now() + 14.5 * 60_000 })
    return preview
  } catch (cause) {
    if (!(cause instanceof ApiError)) throw cause
    if (cause.message.includes('dos vistas previas')) {
      const next = Math.min(...kept.map((item) => item.until))
      throw new ApiError(
        `Ya revisaste dos respaldos seguidos. Podrás revisar otro ${
          Number.isFinite(next)
            ? `a las ${formatTime(new Date(next + 90_000))}`
            : 'en unos 15 minutos'
        }.`,
        400,
      )
    }
    throw cause.status
      ? cause
      : new ApiError('No pudimos conectar con el servidor. Revisa tu conexión.', 0)
  }
}

/**
 * Crea el espacio y devuelve su id. Si el servidor ya no guarda la revisión, se vuelve a analizar el mismo
 * archivo y se sigue; si un intento anterior sí llegó, devuelve el espacio que creó.
 */
export async function importBackup(
  workspace: string,
  file: File,
  zone: string,
  name: string,
): Promise<string> {
  for (let renewed = false; ; renewed = true) {
    const preview = await reviewBackup(workspace, file, zone)
    if (preview.existingWorkspaceId) return preview.existingWorkspaceId
    const forget = () => (kept = kept.filter((item) => item.preview !== preview))
    try {
      const created = await apiRequest<{ workspaceId: string }>(
        path(workspace, 'confirm'),
        {
          method: 'POST',
          body: JSON.stringify({ previewId: preview.previewId, name, confirm: true }),
        },
        true,
      )
      // Ya no dice la verdad: ese respaldo ahora sí tiene un espacio.
      forget()
      return created.workspaceId
    } catch (cause) {
      const gone =
        cause instanceof ApiError && cause.status === 400 && cause.message.includes('caducada')
      if (gone) forget()
      if (renewed || !gone) throw cause
    }
  }
}

function fileBase64(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader()
    reader.onload = () => resolve(String(reader.result).split(',')[1] ?? '')
    reader.onerror = () => reject(new Error('No pudimos leer el archivo.'))
    reader.readAsDataURL(file)
  })
}
