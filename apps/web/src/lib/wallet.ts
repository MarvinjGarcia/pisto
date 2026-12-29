// La billetera: qué cuenta va delante, cuáles asoman detrás y con cuál se paga una tarjeta. Las mismas
// reglas que la app móvil (`home_wallet.dart`).
import type { Account } from './accounts'
import type { MovementPage } from './transactions'

/** Cuántas cuentas asoman detrás de la de delante. */
export const peekCount = 3

const richest = (accounts: Account[]) =>
  accounts.length
    ? accounts.reduce((a, b) => (BigInt(b.balance_minor) > BigInt(a.balance_minor) ? b : a))
    : undefined

/**
 * La que va delante mientras no se haya usado ninguna: la de más saldo de las que suman al total; si
 * no hay, de las de la moneda del espacio, o de todas.
 */
export function defaultFront(accounts: Account[], currency: string): Account | undefined {
  const open = accounts.filter((a) => !a.archived_at)
  const same = open.filter((a) => a.currency === currency)
  return richest(same.filter((a) => a.include_in_total)) ?? richest(same) ?? richest(open)
}

/**
 * Con qué cuenta se paga la tarjeta de crédito: la última que se usó, si sirve; si no, la de más saldo
 * que no sea de crédito. Ninguna si no hay otra de la misma moneda.
 */
export function payingAccount(
  accounts: Account[],
  card: Account,
  last?: string,
): Account | undefined {
  const able = accounts.filter(
    (a) => a.id !== card.id && !a.archived_at && a.currency === card.currency,
  )
  const money = able.filter((a) => a.kind !== 'credit')
  return (
    money.find((a) => a.id === last) ??
    richest(money.filter((a) => a.include_in_total)) ??
    richest(money) ??
    richest(able)
  )
}

/** Las que se ven con el mazo cerrado, de la más lejana a la de delante. */
export function visibleStack(accounts: Account[], front: number): Account[] {
  const behind = Array.from(
    { length: Math.min(peekCount, accounts.length - 1) },
    (_, k) => accounts[(front + k + 1) % accounts.length]!,
  )
  return [...behind.reverse(), accounts[front]!]
}

export interface MoneyFlow {
  income: bigint
  expense: bigint
}
/** Lo que entró y salió en una moneda, en positivo. Las transferencias no cuentan. */
export function flowIn(summary: MovementPage['summary'], currency: string): MoneyFlow {
  const row = summary.find((s) => s.currency === currency)
  const read = (value: string | undefined) => {
    const amount = BigInt(value ?? '0')
    return amount < 0n ? -amount : amount
  }
  return { income: read(row?.income_minor), expense: read(row?.expense_minor) }
}

// Lo que se recuerda en este navegador, por espacio: la última cuenta usada y la que va delante.
const read = (key: string) => {
  try {
    return localStorage.getItem(key) ?? ''
  } catch {
    return '' // El almacenamiento puede no estar disponible (navegación privada).
  }
}
const write = (key: string, value: string) => {
  try {
    localStorage.setItem(key, value)
  } catch {
    /* Es solo una comodidad. */
  }
}
export const lastAccount = (workspace: string) => read(`pisto.lastAccount.${workspace}`)
export const saveLastAccount = (workspace: string, id: string) =>
  write(`pisto.lastAccount.${workspace}`, id)
export const frontAccount = (workspace: string) => read(`pisto.frontAccount.${workspace}`)
export const saveFrontAccount = (workspace: string, id: string) =>
  write(`pisto.frontAccount.${workspace}`, id)
