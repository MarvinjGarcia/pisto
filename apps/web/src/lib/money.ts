/** Las monedas en que se puede tener una cuenta. */
export const currencyCodes = ['HNL', 'USD', 'EUR'] as const

// HNL, USD and EUR use two decimal places. Never round financial input with floats.
export function parseAmountMinor(value: string): string {
  const match = /^(-?)(\d+)(?:[.,](\d{1,2}))?$/.exec(value.trim())
  if (!match)
    throw new Error('Escribe un saldo válido, sin separadores de miles y con máximo dos decimales.')
  const amount = BigInt(match[2]!) * 100n + BigInt((match[3] ?? '').padEnd(2, '0'))
  if (amount > 9007199254740991n) throw new Error('El saldo supera el límite permitido.')
  return (match[1] === '-' ? -amount : amount).toString()
}

/** Lo que se lleva escrito en unidades menores («1250.» vale 1250); nada si no es un importe mayor que cero. */
export function typedMinor(typed: string): bigint | null {
  try {
    const value = BigInt(parseAmountMinor(typed.replace(/\.$/, '')))
    return value > 0n ? value : null
  } catch {
    return null
  }
}

export function formatMoney(minor: string, currency: string): string {
  const amount = BigInt(minor)
  const absolute = amount < 0n ? -amount : amount
  const integer = new Intl.NumberFormat('es-HN', { maximumFractionDigits: 0 }).format(
    absolute / 100n,
  )
  return `${amount < 0n ? '-' : ''}${integer}.${(absolute % 100n).toString().padStart(2, '0')} ${currency}`
}

/** Símbolo con el que se muestra una moneda («L», «$», «€»); otras, por código. */
export function currencySymbol(code: string): string {
  return ({ HNL: 'L', USD: '$', EUR: '€' } as Record<string, string>)[code] ?? code
}

const group = (digits: string) => digits.replace(/\B(?=(\d{3})+(?!\d))/g, ',')

/**
 * Importe legible: «L 1,250.00», «$12.00». Con `signed`, los positivos llevan «+»; los
 * negativos siempre llevan el signo menos tipográfico («−»). Es la misma salida que la app
 * móvil. Solo para mostrar: la aritmética monetaria sigue en unidades menores (`bigint`).
 */
export function formatAmount(
  minor: string | bigint,
  currency: string,
  options: { signed?: boolean } = {},
): string {
  const amount = typeof minor === 'bigint' ? minor : BigInt(minor)
  const absolute = amount < 0n ? -amount : amount
  const cents = (absolute % 100n).toString().padStart(2, '0')
  const sign = amount < 0n ? '−' : options.signed && amount > 0n ? '+' : ''
  const symbol = currencySymbol(currency)
  const gap = symbol === '$' || symbol === '€' ? '' : ' '
  return `${sign}${symbol}${gap}${group((absolute / 100n).toString())}.${cents}`
}

/** Importe que se está escribiendo (`1250.5` → `1,250.5`), sin forzar los decimales. */
export function formatTypedAmount(typed: string): string {
  if (!typed) return '0'
  const [units = '', cents] = typed.split('.')
  const grouped = group(units || '0')
  return typed.includes('.') ? `${grouped}.${cents ?? ''}` : grouped
}

/** El importe en unidades menores escrito como se teclea (`1250` → «12.5»; `1200` → «12»). */
export function typedFromMinor(minor: bigint): string {
  const absolute = minor < 0n ? -minor : minor
  const cents = Number(absolute % 100n)
  const units = (absolute / 100n).toString()
  return cents === 0 ? units : `${units}.${String(cents).padStart(2, '0')}`
}

/**
 * Parte entera y decimales de un importe, para dibujar la cifra grande con los
 * decimales en un tono más suave (como en la app móvil).
 */
export function splitAmount(minor: string | bigint, currency: string) {
  const text = formatAmount(minor, currency)
  const dot = text.lastIndexOf('.')
  const symbol = currencySymbol(currency)
  const body = text.slice(0, dot)
  const negative = body.startsWith('−')
  const units = body.replace('−', '').slice(symbol.length).trim()
  return { negative, symbol, units, cents: text.slice(dot) }
}
