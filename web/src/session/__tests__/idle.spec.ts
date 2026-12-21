import { describe, expect, it } from 'vitest'
import { idleStage, shouldPing } from '../idle'

const MIN = 60_000

describe('idleStage', () => {
  it('warns in the last minute and expires at the limit', () => {
    expect(idleStage(28 * MIN, 0, 30 * MIN)).toBe('active')
    expect(idleStage(29 * MIN, 0, 30 * MIN)).toBe('warn')
    expect(idleStage(30 * MIN, 0, 30 * MIN)).toBe('expired')
  })
})

describe('shouldPing', () => {
  it('pings only when there was activity since the last ping, and not too often', () => {
    expect(shouldPing(10 * MIN, 9 * MIN, 4 * MIN, 30 * MIN)).toBe(true)
    expect(shouldPing(10 * MIN, 3 * MIN, 4 * MIN, 30 * MIN)).toBe(false)
    expect(shouldPing(6 * MIN, 5 * MIN, 4 * MIN, 30 * MIN)).toBe(false)
  })

  it('pings sooner than the limit when the limit is short', () => {
    expect(shouldPing(2 * MIN, 2 * MIN, 0, 5 * MIN)).toBe(true)
  })
})
