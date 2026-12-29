// «Anotar varios»: interpreta una lista escrita a mano como movimientos, uno por renglón. Las mismas
// reglas que la app móvil (`batch_parser.dart`):
//
//   150 almuerzo
//   800 gasolina ayer
//   lunes
//   300 súper
//   +12000 sueldo 15/12
//
// - El importe es el primer número («150», «1,250.50», «L 80», «2 mil», «1.5k»). Con «+» es un ingreso.
// - La fecha puede ir en cualquier parte: «hoy», «ayer», «antier», «lunes» (el último), «15/12»,
//   «15 de diciembre». Sin año, la más reciente que no esté en el futuro.
// - Un renglón con solo una fecha cambia el día de los siguientes.
// - Lo demás es la nota.
import { foldText } from './search'
import { startOfDay } from './format'

export interface BatchLine {
  /** Lo que se escribió, tal cual. */
  source: string
  /** En qué renglón del texto está (desde 0). */
  line: number
  /** `null` si no tiene importe: no se entendió. */
  amountMinor: bigint | null
  income: boolean
  day: Date
  note: string
}

const weekdays: Record<string, number> = {
  domingo: 0,
  lunes: 1,
  martes: 2,
  miercoles: 3,
  jueves: 4,
  viernes: 5,
  sabado: 6,
  dom: 0,
  lun: 1,
  mar: 2,
  mie: 3,
  jue: 4,
  vie: 5,
  sab: 6,
}
const months = [
  'enero ene',
  'febrero feb',
  'marzo',
  'abril abr',
  'mayo may',
  'junio jun',
  'julio jul',
  'agosto ago',
  'septiembre setiembre sep sept set',
  'octubre oct',
  'noviembre nov',
  'diciembre dic',
].map((names) => names.split(' '))

/** Sin tildes ni mayúsculas y con el mismo largo, para poder cortar por posición en el original. */
const plainOf = (text: string) =>
  text
    .split('')
    .map((letter) => foldText(letter).charAt(0) || ' ')
    .join('')
const cut = (text: string, start: number, end: number) =>
  `${text.slice(0, start)} ${text.slice(end)}`

/** Una fecha válida, del año dado o del más reciente sin pasarse de hoy. */
function dateOf(day: number, month: number, year: number | null, today: Date): Date | null {
  if (month < 1 || month > 12 || day < 1 || day > 31) return null
  const date = new Date(year ?? today.getFullYear(), month - 1, day)
  if (date.getMonth() !== month - 1) return null // 31/02
  return year === null && date > today ? new Date(today.getFullYear() - 1, month - 1, day) : date
}

function takeDate(text: string, today: Date): [Date | null, string] {
  const plain = plainOf(text)
  const back = (days: number) =>
    new Date(today.getFullYear(), today.getMonth(), today.getDate() - days)
  /** Corta la fecha sin llevarse el separador que tiene delante. */
  const without = (match: RegExpMatchArray) => {
    const start = match.index! + match[1]!.length
    return cut(text, start, match.index! + match[0].length)
  }

  const numeric = /([\s,(])(\d{1,2})[/-](\d{1,2})(?:[/-](\d{4}|\d{2}))?(?=[\s,).]|$)/.exec(plain)
  if (numeric) {
    const year = numeric[4] ? Number(numeric[4]) + (numeric[4].length === 2 ? 2000 : 0) : null
    const date = dateOf(Number(numeric[2]), Number(numeric[3]), year, today)
    if (date) return [date, without(numeric)]
  }
  for (const match of plain.matchAll(
    /([\s,(])(\d{1,2})\s+(?:de\s+)?([a-z]+)\.?(?:\s+(?:de\s+)?(\d{4}))?(?=[\s,).]|$)/g,
  )) {
    const month = months.findIndex((names) => names.includes(match[3]!))
    if (month < 0) continue
    const date = dateOf(Number(match[2]), month + 1, match[4] ? Number(match[4]) : null, today)
    if (date) return [date, without(match)]
  }
  for (const match of plain.matchAll(/([\s,(])(el\s+)?([a-z]+)(?=[\s,).]|$)/g)) {
    const word = match[3]!
    let date: Date | null = null
    if (word === 'hoy') date = today
    else if (word === 'ayer') date = back(1)
    else if (word === 'antier' || word === 'anteayer') date = back(2)
    else if (word in weekdays) {
      // «mar» también es el mar: en corto solo es un día si va solo o con «el».
      if (word.length <= 3 && plain.trim() !== word && !match[2]) continue
      date = back((today.getDay() - weekdays[word]! + 7) % 7)
    }
    if (date) return [date, without(match)]
  }
  return [null, text]
}

const amountPattern =
  /(^|[\s(])([+-])?\s*(?:(?:lps?|l|hnl|\$|usd)\.?\s*)?(\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?|\d+(?:[.,]\d{1,2})?)\s*(k|mil|lps?|lempiras?)?(?=[\s,).;:]|$)/

function takeAmount(text: string): [bigint | null, boolean, string] {
  const match = amountPattern.exec(plainOf(text))
  if (!match) return [null, false, text]
  // «1,250.50»: la coma separa miles. «12,5»: la coma es el decimal.
  const digits = /,\d{3}/.test(match[3]!)
    ? match[3]!.replace(/,/g, '')
    : match[3]!.replace(/,/g, '.')
  const [whole = '0', cents = ''] = digits.split('.')
  let minor = BigInt(whole) * 100n + BigInt(cents.padEnd(2, '0'))
  if (match[4] === 'k' || match[4] === 'mil') minor *= 1000n
  const start = match.index + match[1]!.length
  return [minor, match[2] === '+', cut(text, start, match.index + match[0].length)]
}

const cleanNote = (text: string) => {
  const note = text
    .replace(/\s+/g, ' ')
    .trim()
    .replace(/^[\s,.;:\-–—]+|[\s,.;:\-–—]+$/g, '')
  return note ? note[0]!.toUpperCase() + note.slice(1) : ''
}

export const understood = (line: BatchLine) => line.amountMinor !== null && line.amountMinor > 0n

export function parseBatch(text: string, now: Date = new Date()): BatchLine[] {
  const today = startOfDay(now)
  let current = today
  const lines: BatchLine[] = []
  text
    .normalize('NFC')
    .split(/\r?\n/)
    .forEach((row, line) => {
      const source = row.trim()
      if (!source) return
      const [day, undated] = takeDate(` ${source} `, today)
      const [amountMinor, income, rest] = takeAmount(undated)
      const note = cleanNote(rest)
      if (amountMinor === null && day && !note) {
        current = day // Solo una fecha: encabeza los renglones que siguen.
        return
      }
      lines.push({ source, line, amountMinor, income, day: day ?? current, note })
    })
  return lines
}
