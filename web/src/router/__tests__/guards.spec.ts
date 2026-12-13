import { describe, expect, it } from 'vitest'
import type { RouteLocationNormalized, RouteMeta } from 'vue-router'
import { resolveNavigation, type SessionView } from '../guards'

function route(name: string, fullPath: string, meta: RouteMeta = {}, query = {}) {
  return { name, fullPath, meta, query } as unknown as RouteLocationNormalized
}

function session(signedIn: boolean, permissions: string[] = []): () => SessionView {
  const s: SessionView = {
    load: async () => {},
    isSignedIn: signedIn,
    can: (p) => permissions.includes(p),
  }
  return () => s
}

describe('resolveNavigation', () => {
  it('sends a signed-out visitor to sign in, remembering where they were going', async () => {
    const result = await resolveNavigation(route('admin-users', '/admin/users'), session(false))
    expect(result).toEqual({ name: 'login', query: { redirect: '/admin/users' } })
  })

  it('lets anyone reach the sign-in page', async () => {
    const result = await resolveNavigation(
      route('login', '/login', { public: true }),
      session(false),
    )
    expect(result).toBe(true)
  })

  it('moves a signed-in user off the sign-in page', async () => {
    const result = await resolveNavigation(
      route('login', '/login', { public: true }, { redirect: '/admin/roles' }),
      session(true),
    )
    expect(result).toBe('/admin/roles')
  })

  it('keeps a user out of a screen they lack the permission for', async () => {
    const result = await resolveNavigation(
      route('admin-roles', '/admin/roles', { permission: 'roles.view' }),
      session(true, ['users.view']),
    )
    expect(result).toEqual({ name: 'dashboard' })
  })

  it('lets a user with the permission through', async () => {
    const result = await resolveNavigation(
      route('admin-roles', '/admin/roles', { permission: 'roles.view' }),
      session(true, ['roles.view']),
    )
    expect(result).toBe(true)
  })
})
