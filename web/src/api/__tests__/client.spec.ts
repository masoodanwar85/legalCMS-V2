import { describe, expect, it } from 'vitest'
import { apiRequest, ApiError } from '../client'

function fakeFetch(status: number, body: unknown): typeof fetch {
  return async () =>
    new Response(body === undefined ? 'not json' : JSON.stringify(body), {
      status,
      headers: { 'Content-Type': 'application/json' },
    })
}

describe('apiRequest', () => {
  it('returns the data envelope on success', async () => {
    const result = await apiRequest<{ status: string }>(
      '/health',
      {},
      fakeFetch(200, { data: { status: 'ok' }, meta: {} }),
    )
    expect(result.data.status).toBe('ok')
  })

  it('throws the error envelope as an ApiError with its code', async () => {
    await expect(
      apiRequest('/matters', {}, fakeFetch(403, { error: { code: 'forbidden', message: 'No' } })),
    ).rejects.toMatchObject({ status: 403, code: 'forbidden', message: 'No' })
  })

  it('carries field errors on the ApiError, and an empty map when there are none', async () => {
    const withFields = apiRequest(
      '/users',
      {},
      fakeFetch(422, {
        error: { code: 'invalid', message: 'Bad', fieldErrors: { email: 'Not an email.' } },
      }),
    )
    await expect(withFields).rejects.toMatchObject({ fieldErrors: { email: 'Not an email.' } })

    const without = apiRequest('/x', {}, fakeFetch(409, { error: { code: 'stale', message: 'S' } }))
    await expect(without).rejects.toMatchObject({ code: 'stale', fieldErrors: {} })
  })

  it('throws on a non-JSON failure instead of a parse error', async () => {
    const promise = apiRequest('/health', {}, fakeFetch(502, undefined))
    await expect(promise).rejects.toBeInstanceOf(ApiError)
    await expect(promise).rejects.toMatchObject({ status: 502, code: 'http_error' })
  })
})
