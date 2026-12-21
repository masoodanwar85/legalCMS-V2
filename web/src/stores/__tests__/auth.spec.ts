import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { api, bindSession } from '@/api/client'
import { connectSession, useAuthStore } from '../auth'

const me = {
  user: { id: 1, firmId: 1, isSuperAdmin: false, name: 'Ada', email: 'a@x.test', status: 'active' },
  permissions: ['users.view'],
  firm: { name: 'Demo', slug: 'demo' },
}

function respond(status: number, body: unknown) {
  return new Response(body === null ? null : JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  })
}

describe('auth store', () => {
  let fetchMock: ReturnType<typeof vi.fn<typeof fetch>>

  beforeEach(() => {
    sessionStorage.clear()
    setActivePinia(createPinia())
    fetchMock = vi.fn<typeof fetch>()
    vi.stubGlobal('fetch', fetchMock)
  })

  afterEach(() => {
    vi.unstubAllGlobals()
    bindSession(null)
  })

  it('signs in, keeps the token for the tab, and loads who it is', async () => {
    const store = useAuthStore()
    connectSession(store, () => {})
    fetchMock
      .mockResolvedValueOnce(respond(200, { data: { ...me, token: 'lcms_abc', expiresAt: '' } }))
      .mockResolvedValueOnce(respond(200, { data: me, meta: {} }))

    await store.signIn('a@x.test', 'pw-pw-pw-pw-pw')

    expect(store.isSignedIn).toBe(true)
    expect(sessionStorage.getItem('legalcms.token')).toBe('lcms_abc')
    expect(store.can('users.view')).toBe(true)
    expect(store.can('roles.delete')).toBe(false)

    const meCall = fetchMock.mock.calls[1]!
    expect(new Headers(meCall[1]?.headers).get('Authorization')).toBe('Bearer lcms_abc')
  })

  it('keeps no token when the password needs a second step, then signs in with the code', async () => {
    const store = useAuthStore()
    connectSession(store, () => {})
    fetchMock
      .mockResolvedValueOnce(
        respond(200, { data: { twoStep: 'two_step', challenge: 'lcmc_x', expiresAt: '' } }),
      )
      .mockResolvedValueOnce(respond(200, { data: { ...me, token: 'lcms_abc', expiresAt: '' } }))
      .mockResolvedValueOnce(respond(200, { data: me, meta: {} }))

    const next = await store.signIn('a@x.test', 'pw-pw-pw-pw-pw')

    expect(next?.twoStep).toBe('two_step')
    expect(store.isSignedIn).toBe(false)
    expect(sessionStorage.getItem('legalcms.token')).toBeNull()

    await store.completeTwoStep('lcmc_x', { code: '123456' })

    expect(store.isSignedIn).toBe(true)
    expect(JSON.parse(String(fetchMock.mock.calls[1]![1]?.body))).toEqual({
      challenge: 'lcmc_x',
      code: '123456',
    })
  })

  it('drops a stale token found at start-up, leaving the redirect to the guard', async () => {
    sessionStorage.setItem('legalcms.token', 'lcms_old')
    const store = useAuthStore()
    const expired = vi.fn<() => void>()
    connectSession(store, expired)
    fetchMock.mockResolvedValueOnce(
      respond(401, { error: { code: 'unauthenticated', message: 'Sign in' } }),
    )

    await store.load()

    expect(store.isSignedIn).toBe(false)
    expect(sessionStorage.getItem('legalcms.token')).toBeNull()
    expect(expired).not.toHaveBeenCalled()
  })

  it('reports a session that expires while in use', async () => {
    sessionStorage.setItem('legalcms.token', 'lcms_abc')
    const store = useAuthStore()
    const expired = vi.fn<() => void>()
    connectSession(store, expired)
    fetchMock
      .mockResolvedValueOnce(respond(200, { data: me, meta: {} }))
      .mockResolvedValueOnce(
        respond(401, { error: { code: 'unauthenticated', message: 'Sign in' } }),
      )

    await store.load()
    await expect(api.get('/users')).rejects.toMatchObject({ status: 401 })

    expect(store.isSignedIn).toBe(false)
    expect(expired).toHaveBeenCalledOnce()
  })

  it('does not treat a wrong password as an expired session', async () => {
    const store = useAuthStore()
    const expired = vi.fn<() => void>()
    connectSession(store, expired)
    fetchMock.mockResolvedValueOnce(
      respond(401, { error: { code: 'invalid_credentials', message: 'Wrong' } }),
    )

    await expect(store.signIn('a@x.test', 'nope')).rejects.toMatchObject({
      code: 'invalid_credentials',
    })
    expect(expired).not.toHaveBeenCalled()
  })

  it('signs out locally even when the API cannot be reached', async () => {
    sessionStorage.setItem('legalcms.token', 'lcms_abc')
    const store = useAuthStore()
    connectSession(store, () => {})
    fetchMock.mockRejectedValueOnce(new TypeError('offline'))

    await store.signOut()

    expect(store.token).toBeNull()
    expect(sessionStorage.getItem('legalcms.token')).toBeNull()
  })
})
