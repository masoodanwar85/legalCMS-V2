import { computed, ref } from 'vue'
import { defineStore } from 'pinia'
import { api, ApiError, bindSession } from '@/api/client'
import type {
  FirmSummary,
  Me,
  SecondStep,
  SignInResponse,
  SignInResult,
  TwoStepSecret,
  User,
} from '@/api/types'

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
  const idleMinutes = ref(30)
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

  /**
   * @returns The second step to take, or null when signed in. No token is
   *          kept until the second step is done.
   */
  async function signIn(email: string, password: string): Promise<SecondStep | null> {
    const { data } = await api.post<SignInResponse>('/auth/login', { email, password })
    if ('twoStep' in data) return data
    await accept(data)
    return null
  }

  /** Finish signing in with a code from the app, or a recovery code. */
  async function completeTwoStep(
    challenge: string,
    answer: { code: string } | { recoveryCode: string },
  ): Promise<void> {
    const { data } = await api.post<SignInResult>('/auth/two-step', { challenge, ...answer })
    await accept(data)
  }

  /** The firm requires two-step: a secret to set it up with, before signing in. */
  async function beginRequiredSetup(challenge: string): Promise<TwoStepSecret> {
    return (await api.post<TwoStepSecret>('/auth/two-step/setup', { challenge })).data
  }

  /** @returns The recovery codes, to be shown once. Signed in afterwards. */
  async function confirmRequiredSetup(challenge: string, code: string): Promise<string[]> {
    const { data } = await api.post<SignInResult>('/auth/two-step/confirm', { challenge, code })
    await accept(data)
    return data.recoveryCodes ?? []
  }

  async function accept(result: SignInResult): Promise<void> {
    setToken(result.token)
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
      if (data.idleMinutes > 0) idleMinutes.value = data.idleMinutes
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

  return {
    token,
    user,
    permissions,
    firm,
    idleMinutes,
    loaded,
    isSignedIn,
    can,
    signIn,
    completeTwoStep,
    beginRequiredSetup,
    confirmRequiredSetup,
    load,
    signOut,
    clear,
  }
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
