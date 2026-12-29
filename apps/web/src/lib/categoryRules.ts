// Qué lleva cada categoría en el mes, cuáles siguen sin icono propio y cuáles se llaman igual. Las mismas
// reglas que la app móvil (`category_month.dart`, `category_form.dart`, `icon_choices.dart`).
import type { Category, CategoryKind } from './categories'
import { categoryIcon, categoryIconCatalog, genericCategoryIcon } from './categoryIcons'
import { foldText } from './search'
import { totalsFor, type CategoryTotal, type Statistics } from './statistics'

/** Sin icono, o con el genérico: se dibuja con su inicial y se le puede proponer uno. */
export const needsIcon = (category: { icon?: string | null }) =>
  categoryIcon(category.icon).id === genericCategoryIcon

/** La que ya se llama así (sin contar mayúsculas ni tildes); si hay varias, antes una abierta. */
export function categoryNamed(
  name: string,
  kind: CategoryKind,
  categories: readonly Category[],
  except?: string,
): Category | undefined {
  const wanted = foldText(name.trim())
  if (!wanted) return undefined
  const same = categories.filter(
    (c) => c.id !== except && c.kind === kind && foldText(c.name.trim()) === wanted,
  )
  return same.find((c) => !c.archived_at) ?? same[0]
}

/** «1 movimiento», «12 movimientos». */
export const movementCount = (count: number) =>
  count === 1 ? '1 movimiento' : `${count} movimientos`

export interface CategoryMonth {
  /** La que va en grande: la del espacio o, si no se usó, otra que sí. */
  currency: string
  total(kind: CategoryKind): bigint
  /** Lo de una categoría, un renglón por moneda y delante la grande. Con `null`, lo que no tiene. */
  of(id: string | null, kind: CategoryKind): CategoryTotal[]
  amount(id: string, kind: CategoryKind): bigint
}
export function categoryMonth(report: Statistics, base: string): CategoryMonth {
  const currency = totalsFor(report, base) ? base : (report.totals[0]?.currency ?? base)
  const totals = totalsFor(report, currency)
  const rows = new Map<string, CategoryTotal[]>()
  const key = (id: string | null, kind: string) => `${kind}/${id ?? ''}`
  for (const row of report.categories) {
    const at = key(row.id, row.kind)
    rows.set(at, [...(rows.get(at) ?? []), row])
  }
  const big = (row: CategoryTotal) => (row.currency === currency ? 0 : 1)
  for (const list of rows.values())
    list.sort((a, b) => big(a) - big(b) || a.currency.localeCompare(b.currency))
  const of = (id: string | null, kind: CategoryKind) => rows.get(key(id, kind)) ?? []
  return {
    currency,
    of,
    total: (kind) => totals?.[kind] ?? 0n,
    amount: (id, kind) => of(id, kind).find((row) => row.currency === currency)?.amount ?? 0n,
  }
}

const common: Record<CategoryKind, string[]> = {
  expense: ['shopping-cart', 'utensils', 'house', 'car', 'heart', 'gift'],
  income: ['briefcase-business', 'banknote', 'trending-up', 'handshake', 'gift', 'piggy-bank'],
}
/**
 * Unos pocos iconos para tener a la vista: el elegido y los de su grupo, y si son pocos se completa con
 * los más corrientes. Sin uno propio, esos.
 */
export function iconChoices(icon: string, kind: CategoryKind): string[] {
  if (icon === genericCategoryIcon) return common[kind]
  const { group } = categoryIcon(icon)
  const near = categoryIconCatalog
    .filter((item) => item.group === group && item.id !== genericCategoryIcon)
    .map((item) => item.id)
  return [...new Set([icon, ...near, ...common[kind]])].slice(0, 6)
}
