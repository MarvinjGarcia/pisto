import { describe, it, expect } from 'vitest'
import {
  currencySymbol,
  formatAmount,
  formatMoney,
  formatTypedAmount,
  parseAmountMinor,
  splitAmount,
  typedFromMinor,
} from '../lib/money'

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

describe('amounts for people, as in the mobile app', () => {
  it('uses the symbol of the currency and the typographic minus', () => {
    expect(formatAmount('125000', 'HNL')).toBe('L 1,250.00')
    expect(formatAmount('1200', 'USD')).toBe('$12.00')
    expect(formatAmount('-67700', 'EUR')).toBe('−€677.00')
    expect(formatAmount('5', 'GTQ')).toBe('GTQ 0.05')
    expect(currencySymbol('HNL')).toBe('L')
  })
  it('shows a plus only when asked, never on zero', () => {
    expect(formatAmount('1500', 'HNL', { signed: true })).toBe('+L 15.00')
    expect(formatAmount('0', 'HNL', { signed: true })).toBe('L 0.00')
    expect(formatAmount('-1500', 'HNL', { signed: true })).toBe('−L 15.00')
  })
  it('keeps every digit beyond 2^53', () => {
    expect(formatAmount('9007199254740991', 'USD')).toBe('$90,071,992,547,409.91')
  })
  it('formats what is being typed without forcing decimals', () => {
    expect(formatTypedAmount('')).toBe('0')
    expect(formatTypedAmount('1250')).toBe('1,250')
    expect(formatTypedAmount('1250.')).toBe('1,250.')
    expect(formatTypedAmount('1250.5')).toBe('1,250.5')
    expect(formatTypedAmount('.5')).toBe('0.5')
  })
  it('turns minor units back into what is typed', () => {
    expect(typedFromMinor(1250n)).toBe('12.50')
    expect(typedFromMinor(1200n)).toBe('12')
    expect(typedFromMinor(5n)).toBe('0.05')
    expect(typedFromMinor(-9007199254740991n)).toBe('90071992547409.91')
  })
  it('splits the big figure into symbol, units and decimals', () => {
    expect(splitAmount('12441000', 'HNL')).toEqual({
      negative: false,
      symbol: 'L',
      units: '124,410',
      cents: '.00',
    })
    expect(splitAmount('-5025', 'USD')).toMatchObject({ negative: true, units: '50', cents: '.25' })
  })
})
