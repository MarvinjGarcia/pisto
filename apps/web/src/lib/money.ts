// HNL, USD and EUR use two decimal places. Never round financial input with floats.
export function parseAmountMinor(value: string): string {
  const match = /^(-?)(\d+)(?:[.,](\d{1,2}))?$/.exec(value.trim())
  if (!match)
    throw new Error('Escribe un saldo válido, sin separadores de miles y con máximo dos decimales.')
  const amount = BigInt(match[2]!) * 100n + BigInt((match[3] ?? '').padEnd(2, '0'))
  if (amount > 9007199254740991n) throw new Error('El saldo supera el límite permitido.')
  return (match[1] === '-' ? -amount : amount).toString()
}

export function formatMoney(minor: string, currency: string): string {
  const amount = BigInt(minor)
  const absolute = amount < 0n ? -amount : amount
  const integer = new Intl.NumberFormat('es-HN', { maximumFractionDigits: 0 }).format(
    absolute / 100n,
  )
  return `${amount < 0n ? '-' : ''}${integer}.${(absolute % 100n).toString().padStart(2, '0')} ${currency}`
}
