import type { RouteLocationNormalized, RouteLocationRaw } from 'vue-router'

declare module 'vue-router' {
  interface RouteMeta {
    /** Reachable signed out: the sign-in page. */
    public?: boolean
    /** Hide the menu bar. */
    bare?: boolean
    /** A permission slug the screen needs. Display only; the API still checks. */
    permission?: string
  }
}

export interface SessionView {
  load: () => Promise<void>
  isSignedIn: boolean
  can: (permission: string) => boolean
}

/**
 * Where a navigation should go instead, or `true` to let it through.
 * Kept apart from the router so it can be tested without one.
 */
export async function resolveNavigation(
  to: RouteLocationNormalized,
  session: () => SessionView,
): Promise<true | RouteLocationRaw> {
  await session().load()
  const s = session()

  if (to.meta.public) {
    // A signed-in user who opens /login goes where they were heading.
    if (s.isSignedIn && to.name === 'login') {
      return typeof to.query.redirect === 'string' ? to.query.redirect : { name: 'dashboard' }
    }
    return true
  }

  if (!s.isSignedIn) {
    return { name: 'login', query: to.fullPath === '/' ? {} : { redirect: to.fullPath } }
  }

  if (to.meta.permission && !s.can(to.meta.permission)) {
    return { name: 'dashboard' }
  }

  return true
}
