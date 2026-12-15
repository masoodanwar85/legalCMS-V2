import { ApiError } from '@/api/client'

/** The API's own message where there is one; it is written for people. */
export function messageOf(e: unknown): string {
  return e instanceof ApiError ? e.message : 'The server could not be reached.'
}

/** Field name -> message, to show beside each input. Empty when none apply. */
export function fieldErrorsOf(e: unknown): Record<string, string> {
  return e instanceof ApiError ? { ...e.fieldErrors } : {}
}

/** Someone else saved this record after it was opened (409 `stale`). */
export function isStale(e: unknown): boolean {
  return e instanceof ApiError && e.code === 'stale'
}
