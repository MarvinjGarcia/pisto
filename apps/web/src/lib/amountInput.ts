// El campo del importe: agrupa los miles mientras se escribe y deja el cursor donde estaba. Lo que se
// guarda es siempre el texto sin comas («1250.5»); el importe exacto lo saca `parseAmountMinor`.
import { formatTypedAmount } from './money'

/** Los dígitos enteros de un movimiento; un saldo admite más. */
const movementUnits = 9

export interface TypedAmount {
  /** Sin comas: «1250.5». */
  typed: string
  /** Como se ve: «1,250.5». */
  text: string
  caret: number
}

/**
 * Lo que queda tras una tecla (o un pegado) en el campo. En un teclado en español la tecla decimal
 * suele ser la coma: la que se acaba de escribir (`inserted`) es el punto decimal; las demás comas son
 * las de los miles. Al pegar, «12,5» es doce y medio y «1,250» es mil doscientos cincuenta.
 */
export function readAmount(
  raw: string,
  caret: number,
  inserted?: string | null,
  maxUnits = movementUnits,
): TypedAmount {
  let text = raw
  if (inserted === ',' && text[caret - 1] === ',')
    text = `${text.slice(0, caret - 1)}.${text.slice(caret)}`
  else if (inserted && inserted.length > 1 && !text.includes('.'))
    text = text.replace(/,(?=\d{1,2}$)/, '.')
  /** Cuántos caracteres que cuentan hay antes del cursor: es lo que no cambia al agrupar. */
  let kept = 0
  let typed = ''
  let point = false
  ;[...text].forEach((char, index) => {
    const digit = /\d/.test(char)
    if (!digit && (char !== '.' || point)) return
    const [units = '', cents = ''] = typed.split('.')
    if (digit && (point ? cents.length >= 2 : units.length >= maxUnits)) return
    if (char === '.') point = true
    typed += char
    if (index < caret) kept++
  })
  const zeros = /^0+(?=\d)/.exec(typed)?.[0].length ?? 0
  typed = typed.slice(zeros)
  kept = Math.max(0, kept - zeros)
  if (typed.startsWith('.')) {
    typed = `0${typed}`
    kept++
  }
  const shown = typed ? formatTypedAmount(typed) : ''
  let at = 0
  while (kept > 0 && at < shown.length) if (shown[at++] !== ',') kept--
  return { typed, text: shown, caret: at }
}
