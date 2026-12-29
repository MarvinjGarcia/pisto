// Qué suma al total, qué parte es cada cuenta y de qué tipo parece por su nombre. Las mismas reglas que
// la app móvil (`accounts_screen.dart`, `account_detail_screen.dart`, `account_style.dart`).
import type { Account, AccountKind } from './accounts'
import { foldText, hasWord } from './search'

/** Lo que suma cada moneda: también las archivadas que siguen contando, para que cuadre con la Billetera. */
export function accountTotals(accounts: Account[]): Map<string, bigint> {
  const totals = new Map<string, bigint>()
  for (const { include_in_total, currency, balance_minor } of accounts)
    if (include_in_total) totals.set(currency, (totals.get(currency) ?? 0n) + BigInt(balance_minor))
  return totals
}

export interface MoneyTotal {
  currency: string
  total: bigint
  /** Lo que hay y lo que se debe en esa moneda, los dos en positivo. */
  have: bigint
  owe: bigint
  /** Las demás monedas con algo. */
  others: { currency: string; total: bigint }[]
}
/** El total en grande: en la moneda del espacio si hay cuentas en ella. */
export function moneyTotal(accounts: Account[], base: string): MoneyTotal | null {
  const totals = accountTotals(accounts)
  if (!totals.size) return null
  const codes = [...totals.keys()].sort()
  const currency = totals.has(base) ? base : codes[0]!
  let have = 0n
  let owe = 0n
  for (const account of accounts) {
    if (!account.include_in_total || account.currency !== currency) continue
    const balance = BigInt(account.balance_minor)
    if (balance > 0n) have += balance
    else owe -= balance
  }
  return {
    currency,
    total: totals.get(currency)!,
    have,
    owe,
    others: codes
      .filter((code) => code !== currency && totals.get(code) !== 0n)
      .map((code) => ({ currency: code, total: totals.get(code)! })),
  }
}

/**
 * Qué parte de tu dinero (en su moneda) está en esta cuenta, en porcentaje entero. Una deuda no es
 * dinero que tengas, y si es la única con saldo, «100 %» no dice nada.
 */
export function moneyShare(account: Account, accounts: Account[]): number | null {
  const balance = BigInt(account.balance_minor)
  if (!account.include_in_total || balance <= 0n) return null
  let total = 0n
  for (const other of accounts)
    if (
      !other.archived_at &&
      other.include_in_total &&
      other.currency === account.currency &&
      BigInt(other.balance_minor) > 0n
    )
      total += BigInt(other.balance_minor)
  if (total <= balance) return null
  return Math.round(Number((balance * 10000n) / total) / 100)
}

const kindWords: [AccountKind, string[]][] = [
  [
    'credit',
    [
      'tarjeta',
      'visa',
      'mastercard',
      'master card',
      'amex',
      'american express',
      'credito',
      'credit',
    ],
  ],
  ['cash', ['efectivo', 'caja', 'billetera', 'cartera', 'cash', 'bolsillo', 'monedero']],
  ['cooperative', ['cooperativa', 'coope', 'credit union']],
  [
    'bank',
    [
      'banco',
      'bank',
      'bac',
      'ficohsa',
      'atlantida',
      'occidente',
      'banpais',
      'davivienda',
      'lafise',
      'promerica',
      'bancolombia',
      'banrural',
      'cuenta',
      'ahorro',
      'corriente',
      'nomina',
      'paypal',
      'cuscatlan',
    ],
  ],
]
/** El tipo que sugiere el nombre de una cuenta; nada si no se reconoce. */
export function suggestAccountKind(name: string): AccountKind | null {
  const text = foldText(name.trim())
  if (!text) return null
  return kindWords.find(([, words]) => hasWord(text, words))?.[0] ?? null
}
