/**
 * The one place the app talks to the ColdBox API.
 *
 * Every API response is either `{ data, meta }` or `{ error: { code, message } }`.
 * This client unwraps the first and throws the second as an ApiError, so a
 * screen never has to inspect the envelope itself.
 */

export interface ApiSuccess<T> {
  data: T
  meta: Record<string, unknown>
}

export interface ApiFailure {
  error: { code: string; message: string }
}

export class ApiError extends Error {
  constructor(
    public readonly status: number,
    public readonly code: string,
    message: string,
  ) {
    super(message)
    this.name = 'ApiError'
  }
}

const BASE = '/api/v1'

export async function apiRequest<T>(
  path: string,
  init: RequestInit = {},
  fetchImpl: typeof fetch = fetch,
): Promise<ApiSuccess<T>> {
  const headers = new Headers(init.headers)
  headers.set('Accept', 'application/json')
  if (init.body && !headers.has('Content-Type')) {
    headers.set('Content-Type', 'application/json')
  }

  const response = await fetchImpl(`${BASE}${path}`, { ...init, headers })

  let body: unknown = null
  try {
    body = await response.json()
  } catch {
    // A non-JSON body (a proxy error page, an empty 502) is still a failure
    // the caller must see, not a parse exception.
  }

  if (!response.ok || (body !== null && typeof body === 'object' && 'error' in body)) {
    const failure = (body as ApiFailure | null)?.error
    throw new ApiError(
      response.status,
      failure?.code ?? 'http_error',
      failure?.message ?? `Request failed with status ${response.status}`,
    )
  }

  return body as ApiSuccess<T>
}

export const api = {
  get: <T>(path: string) => apiRequest<T>(path),
  post: <T>(path: string, payload: unknown) =>
    apiRequest<T>(path, { method: 'POST', body: JSON.stringify(payload) }),
  put: <T>(path: string, payload: unknown) =>
    apiRequest<T>(path, { method: 'PUT', body: JSON.stringify(payload) }),
  delete: <T>(path: string) => apiRequest<T>(path, { method: 'DELETE' }),
}
