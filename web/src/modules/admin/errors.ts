import { ApiError } from '@/api/client'

/** The API's own message where there is one; it is written for people. */
export function messageOf(e: unknown): string {
  return e instanceof ApiError ? e.message : 'The server could not be reached.'
}
