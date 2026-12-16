import { describe, expect, it } from 'vitest'
import { formatMinutes, formatMoney, labelOf, newIdempotencyKey, stateBadge } from '../api'

describe('billing helpers', () => {
  it('formats money as Australian dollars', () => {
    expect(formatMoney('330.00')).toBe('$330.00')
    expect(formatMoney(1234.5)).toBe('$1,234.50')
    expect(formatMoney(null)).toBe('')
  })

  it('formats minutes as hours and minutes', () => {
    expect(formatMinutes(6)).toBe('6m')
    expect(formatMinutes(60)).toBe('1h')
    expect(formatMinutes(90)).toBe('1h 30m')
    expect(formatMinutes('')).toBe('')
  })

  it('turns codes into labels', () => {
    expect(labelOf('in_person')).toBe('In person')
  })

  it('names each billing state', () => {
    expect(stateBadge('unbilled').label).toBe('Unbilled')
    expect(stateBadge('reserved').label).toBe('On a draft')
    expect(stateBadge('written_off').label).toBe('Written off')
  })

  it('makes a different idempotency key each time', () => {
    expect(newIdempotencyKey()).not.toBe(newIdempotencyKey())
  })
})
