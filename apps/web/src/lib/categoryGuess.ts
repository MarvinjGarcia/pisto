// Adivina la categoría de una nota («Uber» → Transporte) con lo que ya se sabe. Las mismas reglas, en el
// mismo orden, que la app móvil (`category_guess.dart`):
//
// 1. La misma nota en movimientos anteriores de ese tipo (la categoría más usada).
// 2. Su primera palabra en movimientos anteriores («uber centro» → lo que fue «uber aeropuerto»).
// 3. Una categoría cuyo nombre aparece en la nota («gasolina» → Gasolina).
// 4. El tema de la nota: la categoría que lleva el mismo icono o, si no, uno parecido («KFC» → la que
//    lleva la hamburguesa) o del mismo grupo.
//
// Sin pistas, `null`: la persona elige.
import type { Category } from './categories'
import { categoryIcon, genericCategoryIcon } from './categoryIcons'
import { suggestCategory } from './categorySuggestions'
import { foldText } from './search'
import type { Movement } from './transactions'

type Counts = Map<string, number>

/** Iconos que dicen casi lo mismo: quien solo tiene «Comida rápida» lleva ahí la pizza y el pollo. */
const alike = [
  ['hamburger', 'pizza', 'drumstick', 'sandwich'],
  ['cake', 'donut', 'ice-cream-cone'],
]

const normal = (note: string) =>
  foldText(note)
    .replace(/[^a-z0-9 ]/g, ' ')
    .trim()
    .replace(/\s+/g, ' ')
const firstWord = (text: string) => {
  const word = text.split(' ')[0]!
  return word.length >= 3 && !/^\d+$/.test(word) ? word : null
}
const top = (counts: Counts | undefined) =>
  counts?.size ? [...counts].sort((a, b) => b[1] - a[1])[0]![0] : null
/** El icono de una categoría: el suyo o, si no tiene, el que sugiere su nombre. */
const iconOf = (category: Category) =>
  category.icon ?? suggestCategory(category.name, category.kind)?.icon ?? genericCategoryIcon

export class CategoryGuess {
  private readonly categories: Category[]
  private readonly byNote = new Map<string, Counts>()
  private readonly byWord = new Map<string, Counts>()
  private readonly uses: Counts = new Map()

  constructor(categories: Category[], history: Movement[] = []) {
    this.categories = categories.filter((c) => !c.archived_at)
    for (const movement of history) {
      const id = movement.category_id
      if (movement.deleted_at || !id || !this.categories.some((c) => c.id === id)) continue
      this.learn(movement.kind, movement.note, id)
    }
  }

  /** Anota que esa nota fue a esa categoría: la siguiente igual ya sale con ella. */
  learn(kind: string, note: string, categoryId: string) {
    this.uses.set(categoryId, (this.uses.get(categoryId) ?? 0) + 1)
    const text = normal(note)
    if (!text) return
    const add = (map: Map<string, Counts>, key: string) => {
      const counts = map.get(key) ?? new Map<string, number>()
      counts.set(categoryId, (counts.get(categoryId) ?? 0) + 1)
      map.set(key, counts)
    }
    add(this.byNote, `${kind}|${text}`)
    const word = firstWord(text)
    if (word) add(this.byWord, `${kind}|${word}`)
  }

  guess(note: string, kind: string): string | null {
    const text = normal(note)
    const ofKind = this.categories.filter((c) => c.kind === kind)
    if (!text || !ofKind.length) return null
    const word = firstWord(text)
    const seen =
      top(this.byNote.get(`${kind}|${text}`)) ??
      (word ? top(this.byWord.get(`${kind}|${word}`)) : null)
    if (seen) return seen
    // El nombre más largo gana: «comida rápida» antes que «comida».
    const named = ofKind
      .filter((c) => normal(c.name) && ` ${text} `.includes(` ${normal(c.name)} `))
      .sort((a, b) => b.name.length - a.name.length)
    if (named.length) return named[0]!.id
    const theme = suggestCategory(note, kind)?.icon
    if (!theme || theme === genericCategoryIcon) return null
    const same = ofKind.find((c) => iconOf(c) === theme)
    if (same) return same.id
    const mostUsed = (test: (icon: string) => boolean) =>
      ofKind
        .filter((c) => iconOf(c) !== genericCategoryIcon && test(iconOf(c)))
        .sort((a, b) => (this.uses.get(b.id) ?? 0) - (this.uses.get(a.id) ?? 0))[0]?.id
    const kin = alike.find((icons) => icons.includes(theme)) ?? []
    const group = categoryIcon(theme).group
    return (
      mostUsed((icon) => kin.includes(icon)) ??
      mostUsed((icon) => categoryIcon(icon).group === group) ??
      null
    )
  }
}
