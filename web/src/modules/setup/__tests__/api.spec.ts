import { describe, expect, it } from 'vitest'
import { formatNumber } from '../api'

describe('formatNumber', () => {
  it('pads the value after the prefix', () => {
    expect(formatNumber('M', 5, 42)).toBe('M00042')
  })

  it('never cuts a value longer than the padding', () => {
    expect(formatNumber('', 3, 123456)).toBe('123456')
  })
})
