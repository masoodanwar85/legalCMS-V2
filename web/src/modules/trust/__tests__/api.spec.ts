import { describe, expect, it } from 'vitest'
import { BASIS_LABELS, AUTHORITY_BASES, PAYMENT_FORMS, isDebit, lastMonthEnd } from '../api'

describe('trust helpers', () => {
  it('finds the latest month end that can be reconciled', () => {
    expect(lastMonthEnd('2026-12-19')).toBe('2026-11-30')
    expect(lastMonthEnd('2024-03-01')).toBe('2024-02-29')
    expect(lastMonthEnd('2026-01-10')).toBe('2025-12-31')
  })

  it('tells a ledger in debit', () => {
    expect(isDebit('-0.01')).toBe(true)
    expect(isDebit('0.00')).toBe(false)
    expect(isDebit('12.00')).toBe(false)
  })

  it('pays out of trust only by cheque or EFT', () => {
    expect([...PAYMENT_FORMS]).toEqual(['eft', 'cheque'])
  })

  it('labels every authority basis', () => {
    for (const basis of AUTHORITY_BASES) expect(BASIS_LABELS[basis]).toBeTruthy()
  })
})
