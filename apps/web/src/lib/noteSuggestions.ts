// Las notas que ya se escribieron en una categoría («Netflix», «Uber»), para ponerlas de un toque. Las
// mismas reglas que la app móvil y que la API (`note_suggestions.dart`, `…/note-suggestions`).
import { foldText } from './search'
import type { Movement } from './transactions'

/** Una nota más larga es una frase, no un detalle que se repita: no se ofrece. */
const maxLength = 24
export const maxNoteSuggestions = 6

const tidy = (note: string) => note.trim().replace(/\s+/g, ' ')
/** La nota como se compara: sin mayúsculas, tildes ni espacios de más. */
export const noteKey = (note: string) => foldText(tidy(note))

/** Las del historial cargado: las más repetidas primero y, a igualdad, las más recientes. */
export function noteSuggestions(
  history: Movement[],
  kind: string,
  categoryId: string | null,
): string[] {
  if (kind !== 'transfer' && !categoryId) return []
  const seen = new Map<string, { text: string; last: number; count: number }>()
  for (const movement of history) {
    if (movement.deleted_at || movement.kind !== kind) continue
    if ((movement.category_id ?? null) !== (kind === 'transfer' ? null : categoryId)) continue
    const text = tidy(movement.note)
    if (!text || text.length > maxLength) continue
    const at = Date.parse(movement.occurred_at)
    const entry = seen.get(noteKey(text)) ?? { text, last: at, count: 0 }
    entry.count++
    if (at > entry.last) Object.assign(entry, { last: at, text })
    seen.set(noteKey(text), entry)
  }
  return [...seen.values()]
    .sort((a, b) => b.count - a.count || b.last - a.last || a.text.localeCompare(b.text, 'es'))
    .slice(0, maxNoteSuggestions)
    .map((entry) => entry.text)
}

/**
 * Lo que se ofrece cuando ya contestó el servidor, que mira todo el historial: las que ya se veían
 * siguen en su sitio y las nuevas van detrás, para que no cambien justo al ir a tocarlas.
 */
export function mergeNotes(recent: string[], server: string[] | undefined): string[] {
  if (!server) return recent
  const known = new Set(server.map(noteKey))
  const shown = recent.filter((text) => known.has(noteKey(text)))
  const keys = new Set(shown.map(noteKey))
  return [...shown, ...server.filter((text) => !keys.has(noteKey(text)))].slice(
    0,
    maxNoteSuggestions,
  )
}

/** Las que casan con lo que se va escribiendo; con la nota vacía, o ya igual a una, salen todas. */
export function matchingNotes(suggestions: string[], typed: string): string[] {
  const needle = noteKey(typed)
  if (!needle || suggestions.some((text) => noteKey(text) === needle)) return suggestions
  return suggestions.filter((text) => noteKey(text).includes(needle))
}
