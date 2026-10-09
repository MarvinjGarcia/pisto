import { describe, it, expect } from 'vitest'
import { parseAmountMinor, formatMoney } from '../lib/money'

describe('exact monetary values', () => {
  it('converts decimal strings without floating point rounding', () => {
    expect(parseAmountMinor('0.29')).toBe('29')
    expect(parseAmountMinor('-500,50')).toBe('-50050')
    expect(parseAmountMinor(' 12 ')).toBe('1200')
    expect(parseAmountMinor('-0.00')).toBe('0')
    expect(parseAmountMinor('90071992547409.91')).toBe('9007199254740991')
  })
  it('rejects invalid precision, notation, grouping and out-of-range amounts', () => {
    for (const value of ['', 'NaN', '1e3', '12.345', '1,000.00', '90071992547409.92']) {
      expect(() => parseAmountMinor(value)).toThrow(/saldo/)
    }
  })
  it('formats negative amounts and large aggregate balances exactly', () => {
    expect(formatMoney('-29', 'USD')).toBe('-0.29 USD')
    expect(formatMoney('18014398509481982', 'HNL')).toBe('180,143,985,094,819.82 HNL')
  })
})
