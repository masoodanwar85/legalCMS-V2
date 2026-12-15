import { describe, expect, it } from 'vitest'
import { ApiError } from '@/api/client'
import { fieldErrorsOf, isStale, messageOf } from '../errors'

describe('admin error helpers', () => {
  it('reads field errors from an ApiError, and nothing from anything else', () => {
    const e = new ApiError(422, 'invalid', 'Bad', { name: 'Required.' })
    expect(fieldErrorsOf(e)).toEqual({ name: 'Required.' })
    expect(fieldErrorsOf(new Error('boom'))).toEqual({})
  })

  it('recognises a stale edit by its code', () => {
    expect(isStale(new ApiError(409, 'stale', 'Reload'))).toBe(true)
    expect(isStale(new ApiError(409, 'conflict', 'Taken'))).toBe(false)
  })

  it('keeps the API message, and hides a network failure behind a plain one', () => {
    expect(messageOf(new ApiError(422, 'invalid', 'Bad'))).toBe('Bad')
    expect(messageOf(new TypeError('fetch failed'))).toBe('The server could not be reached.')
  })
})
