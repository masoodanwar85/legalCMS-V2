import { afterEach, describe, expect, it, vi } from 'vitest'
import {
  chosenCharges,
  emailBadge,
  emailInvoice,
  formatMinutes,
  formatMoney,
  labelOf,
  newIdempotencyKey,
  stateBadge,
  unbilledWork,
} from '../api'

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

describe('choosing what to bill', () => {
  afterEach(() => vi.unstubAllGlobals())

  it('leaves out an empty list, which the API refuses', () => {
    expect(chosenCharges([1, 2], [])).toEqual({ timeEntryIds: [1, 2] })
    expect(chosenCharges([], [])).toEqual({})
  })

  it('reads every page, and offers only what an invoice can take', async () => {
    const asked: string[] = []
    const reply = (data: unknown[], hasNext: boolean) =>
      new Response(JSON.stringify({ data, meta: { hasNext } }), { status: 200 })
    vi.stubGlobal('fetch', async (url: string) => {
      asked.push(url)
      if (url.includes('/disbursements')) {
        return reply(
          [
            { id: 9, paidFrom: 'trust' },
            { id: 8, paidFrom: 'firm' },
          ],
          false,
        )
      }
      return url.includes('page=1')
        ? reply(
            [
              { id: 3, chargeBasis: 'hourly' },
              { id: 2, chargeBasis: 'no_charge' },
            ],
            true,
          )
        : reply([{ id: 1, chargeBasis: 'hourly' }], false)
    })

    const work = await unbilledWork(7)

    expect(work.time.map((t) => t.id)).toEqual([1, 3])
    expect(work.disbursements.map((d) => d.id)).toEqual([8])
    expect(asked.every((url) => url.includes('state=unbilled'))).toBe(true)
  })
})

describe('emailing an invoice', () => {
  afterEach(() => vi.unstubAllGlobals())

  it('sends the key, so a retry cannot email the client twice', async () => {
    let key: string | null = null
    vi.stubGlobal('fetch', async (_url: string, init: RequestInit) => {
      key = new Headers(init.headers).get('Idempotency-Key')
      return new Response(JSON.stringify({ data: { id: 1, status: 'sent' }, meta: {} }))
    })

    await emailInvoice(5, { to: 'a@example.test', subject: 's', body: 'b' }, 'one-key')

    expect(key).toBe('one-key')
  })

  it('never calls an email sent unless it was', () => {
    expect(emailBadge('sent').label).toBe('Sent')
    expect(emailBadge('sending').label).toBe('Not confirmed')
    expect(emailBadge('logged').label).toContain('not sent')
    expect(emailBadge('failed').label).toBe('Not sent')
  })
})
