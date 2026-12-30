// El comercio que nombra la nota de un movimiento («MC DONALDS SPS» → McDonald's). La lista sale de
// `design/merchants`, la misma que usa la app móvil (`features/merchants`).
import { commonThings, merchants } from '../assets/merchants.generated'
import { categoryIcon, genericCategoryIcon } from './categoryIcons'
import { foldText } from './search'

/** Los colores de una marca, ya ajustados al fondo. Su silueta está en `public/merchants/<id>.svg`. */
export interface MerchantLogo {
  tint: string
  light: string
  dark: string
}
export interface Merchant {
  id: string
  /** Sin tildes ni signos. Con `$` al final debe coincidir completa; sin él basta con que empiece así. */
  words: string[]
  logo?: MerchantLogo
  /** Sin logo: un icono del catálogo de categorías más preciso que el de la categoría. */
  icon?: string
}

/** Una sola expresión con un grupo por comercio: se busca en cada fila que se dibuja. */
function finder(list: Merchant[]) {
  const pattern = new RegExp(
    `(?:^| )(?:${list
      .map(({ words }) => `(${words.map((word) => word.replace('$', '(?= |$$)')).join('|')})`)
      .join('|')})`,
  )
  return (text: string): Merchant | null => {
    const match = pattern.exec(text)
    return match ? list[match.slice(1).findIndex((group) => group !== undefined)]! : null
  }
}
const brand = finder(merchants)
const thing = finder(commonThings)

/**
 * El comercio de una nota o `null`. Si nombra varios, el primero: «Uber a Starbucks» es un viaje. Sin
 * comercio, la cosa corriente que nombra («Pollo con papas»).
 */
export function merchantOf(note: string | null | undefined): Merchant | null {
  const text = foldText(note ?? '')
    .replace(/[^a-z0-9]+/g, ' ')
    .trim()
  return text ? (brand(text) ?? thing(text)) : null
}

/** El comercio que da nombre a una categoría sin icono propio: «Amazon» lleva su logo, no una «A». */
export function merchantOfCategory(
  category: { name?: string | null; icon?: string | null } | undefined,
): Merchant | null {
  if (!category || categoryIcon(category.icon).id !== genericCategoryIcon) return null
  const merchant = merchantOf(category.name)
  return merchant?.logo ? merchant : null
}

/** Los colores de un logo como variables; `.merchant` (components.css) elige los del tema. */
export const logoColors = ({ tint, light, dark }: MerchantLogo) => ({
  '--logo-tint': tint,
  '--logo-light': light,
  '--logo-dark': dark,
})
