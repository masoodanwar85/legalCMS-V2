import { computed, ref } from 'vue'
import { defineStore } from 'pinia'
import { api, ApiError, bindSession } from '@/api/client'
import type { FirmSummary, Me, SignInResult, User } from '@/api/types'

/**
 * sessionStorage, not localStorage: the token dies with the tab, so a shared
 * office computer does not stay signed in to a law firm overnight. The API
 * expires it after 12 hours regardless.
 */
const TOKEN_KEY = 'legalcms.token'

export const useAuthStore = defineStore('auth', () => {
  const token = ref<string | null>(sessionStorage.getItem(TOKEN_KEY))
  const user = ref<User | null>(null)
  const permissions = ref<string[]>([])
  const firm = ref<FirmSummary | null>(null)
  /** Set once /auth/me has been asked, so the guard asks only once per load. */
  const loaded = ref(false)

  const isSignedIn = computed(() => token.value !== null && user.value !== null)

  function setToken(value: string | null) {
    token.value = value
    if (value) {
      sessionStorage.setItem(TOKEN_KEY, value)
    } else {
      sessionStorage.removeItem(TOKEN_KEY)
    }
  }

  function clear() {
    setToken(null)
    user.value = null
    permissions.value = []
    firm.value = null
    loaded.value = true
  }

  /** For display only: the API is what refuses. */
  function can(permission: string): boolean {
    return user.value?.isSuperAdmin === true || permissions.value.includes(permission)
  }

  async function signIn(email: string, password: string): Promise<void> {
    const { data } = await api.post<SignInResult>('/auth/login', { email, password })
    setToken(data.token)
    await load(true)
  }

  /** Who the stored token belongs to. A token the API refuses is dropped. */
  async function load(force = false): Promise<void> {
    if (loaded.value && !force) return
    if (!token.value) {
      clear()
      return
    }
    try {
      const { data } = await api.get<Me>('/auth/me')
      user.value = data.user
      permissions.value = data.permissions
      firm.value = data.firm
      loaded.value = true
    } catch (e) {
      if (e instanceof ApiError && (e.status === 401 || e.status === 403)) {
        clear()
        return
      }
      throw e
    }
  }

  async function signOut(): Promise<void> {
    try {
      if (token.value) await api.post('/auth/logout', {})
    } catch {
      // Signing out locally must work even when the API cannot be reached.
    } finally {
      clear()
    }
  }

  return { token, user, permissions, firm, loaded, isSignedIn, can, signIn, load, signOut, clear }
})

/**
 * Give the API client the token, and tell the app when the API stops
 * accepting it. Called once from main.ts with the router's redirect.
 */
export function connectSession(store: ReturnType<typeof useAuthStore>, onExpired: () => void) {
  bindSession({
    token: () => store.token,
    onUnauthorized: () => {
      // Only a session that was in use has "expired". A stale token found at
      // start-up is the route guard's business, mid-navigation.
      const wasSignedIn = store.isSignedIn
      store.clear()
      if (wasSignedIn) onExpired()
    },
  })
}
