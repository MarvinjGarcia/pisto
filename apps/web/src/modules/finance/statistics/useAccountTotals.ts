import { ref, shallowRef } from 'vue'
import type { Account } from '../../../lib/accounts'
import { totalsFor, type CurrencyTotals, type Statistics } from '../../../lib/statistics'

/**
 * Lo que entró y salió por cada cuenta: un informe por cuenta, el mismo que el del período, así que las
 * partes suman el total. Se guarda para que pasar a «Por categoría» y volver no lo pida otra vez.
 */
export function useAccountTotals(ask: (account: Account) => Promise<Statistics>) {
  const totals = shallowRef<Map<string, CurrencyTotals | undefined> | null>(null)
  const failed = ref(false)
  let asked: Statistics | null = null
  let period = ''

  /** `report` es el informe que se está viendo: con uno nuevo se vuelve a pedir. */
  async function load(report: Statistics, key: string, accounts: Account[], retry = false) {
    if (asked === report && period === key && !retry) return
    asked = report
    failed.value = false
    // Lo de otro período no se enseña bajo un título que no es el suyo.
    if (period !== key) totals.value = null
    period = key
    const stale = () => asked !== report || period !== key
    try {
      const reports = await Promise.all(accounts.map(ask))
      if (stale()) return
      totals.value = new Map(
        accounts.map((account, i) => [account.id, totalsFor(reports[i]!, account.currency)]),
      )
    } catch {
      if (!stale()) failed.value = true
    }
  }
  return { totals, failed, load }
}
