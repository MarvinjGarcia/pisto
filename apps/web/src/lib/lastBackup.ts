// Cuándo se guardó el último respaldo de cada espacio desde este navegador. Las mismas reglas y palabras
// que la app (`last_backup.dart`).
const key = (workspace: string) => `pisto.lastBackup.${workspace}`

export function readLastBackup(workspace: string): Date | null {
  try {
    const at = new Date(localStorage.getItem(key(workspace)) ?? '')
    return Number.isNaN(at.getTime()) ? null : at
  } catch {
    return null
  }
}
export function saveLastBackup(workspace: string, at: Date) {
  try {
    localStorage.setItem(key(workspace), at.toISOString())
  } catch {
    /* Solo sirve para recordarlo. */
  }
}

/** Días del calendario entre las dos fechas; en UTC, un cambio de hora no acorta ni alarga un día. */
const days = (at: Date, now: Date) =>
  (Date.UTC(now.getFullYear(), now.getMonth(), now.getDate()) -
    Date.UTC(at.getFullYear(), at.getMonth(), at.getDate())) /
  86_400_000

export function lastBackupText(at: Date, now = new Date()): string {
  const passed = days(at, now)
  if (passed <= 0) return 'hoy'
  if (passed === 1) return 'ayer'
  if (passed < 60) return `hace ${passed} días`
  return passed < 365 ? `hace ${Math.floor(passed / 30)} meses` : 'hace más de un año'
}
/** ¿Ya toca otro? Quien nunca ha guardado ninguno no recibe avisos: puede que no lo necesite. */
export const backupIsOld = (at: Date | null, now = new Date()) => !!at && days(at, now) > 30
