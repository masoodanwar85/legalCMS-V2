/**
 * Sign out when idle (A03.7), the browser's half. The API ends a sign-in it
 * has not seen for the firm's limit; this warns a minute before and signs out
 * at the limit, so nobody is left looking at a screen that no longer works.
 *
 * Activity is kept in localStorage, which every tab of the app shares, so
 * working in one tab keeps the others signed in, and signing out for being
 * idle in one signs out all of them. Only a time is stored there, never a token.
 */

export const ACTIVITY_KEY = 'legalcms.activity'
export const SIGNOUT_KEY = 'legalcms.idle-signout'
export const WARN_MS = 60_000
/** At most this long between keep-alive calls while someone is working. */
export const PING_MS = 5 * 60_000

export type IdleStage = 'active' | 'warn' | 'expired'

export function idleStage(now: number, lastActivity: number, limitMs: number): IdleStage {
  const idle = now - lastActivity
  if (idle >= limitMs) return 'expired'
  if (idle >= limitMs - WARN_MS) return 'warn'
  return 'active'
}

/**
 * The API counts a sign-in as used when a request arrives, so someone typing
 * a long note with no request in between needs one sent for them. Often
 * enough that the server's clock never runs out first.
 */
export function shouldPing(now: number, lastActivity: number, lastPing: number, limitMs: number) {
  return lastActivity > lastPing && now - lastPing >= Math.min(PING_MS, limitMs / 3)
}

export function lastActivity(): number {
  return Number(localStorage.getItem(ACTIVITY_KEY)) || Date.now()
}

export function recordActivity(now = Date.now()): void {
  localStorage.setItem(ACTIVITY_KEY, String(now))
}
