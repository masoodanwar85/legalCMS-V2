import { describe, expect, it } from 'vitest'
import { apiDownload, apiRequest, ApiError, filenameOf } from '../client'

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

describe('uploads and downloads', () => {
  it('leaves a FormData body to set its own multipart type', async () => {
    let sent: Headers | null = null
    const capture: typeof fetch = async (_url, init) => {
      sent = new Headers(init?.headers)
      return new Response(JSON.stringify({ data: {}, meta: {} }), { status: 201 })
    }
    const form = new FormData()
    form.append('title', 'Letter')
    await apiRequest('/documents', { method: 'POST', body: form }, capture)
    expect(sent!.has('Content-Type')).toBe(false)
  })

  it('reads the UTF-8 file name before the plain one', () => {
    expect(
      filenameOf(`attachment; filename="Will_.docx"; filename*=UTF-8''Will%20%C3%A9.docx`),
    ).toBe('Will é.docx')
    expect(filenameOf('attachment; filename="Letter.pdf"')).toBe('Letter.pdf')
    expect(filenameOf(null, 'file')).toBe('file')
  })

  it('returns the bytes of a download, and throws a refusal as an ApiError', async () => {
    const ok: typeof fetch = async () =>
      new Response('PDF', {
        status: 200,
        headers: { 'Content-Disposition': 'attachment; filename="a.pdf"' },
      })
    const got = await apiDownload('/document-files/1', ok)
    expect(got.filename).toBe('a.pdf')
    expect(await got.blob.text()).toBe('PDF')

    const refused: typeof fetch = async () =>
      new Response(JSON.stringify({ error: { code: 'not_found', message: 'No such file.' } }), {
        status: 404,
      })
    await expect(apiDownload('/document-files/2', refused)).rejects.toMatchObject({
      status: 404,
      code: 'not_found',
    })
  })
})
