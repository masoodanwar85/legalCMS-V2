/**
 * The one place the app talks to the ColdBox API.
 *
 * Every API response is either `{ data, meta }` or
 * `{ error: { code, message, fieldErrors? } }`.
 * This client unwraps the first and throws the second as an ApiError, so a
 * screen never has to inspect the envelope itself.
 */

export interface ApiSuccess<T> {
  data: T
  meta: Record<string, unknown>
}

export interface ApiFailure {
  error: { code: string; message: string; fieldErrors?: Record<string, string> }
}

export class ApiError extends Error {
  constructor(
    public readonly status: number,
    public readonly code: string,
    message: string,
    /** Field name -> message, for a refusal a form can show beside its inputs. */
    public readonly fieldErrors: Record<string, string> = {},
  ) {
    super(message)
    this.name = 'ApiError'
  }
}

const BASE = '/api/v1'

/**
 * How the client learns the session without importing the store, which would
 * make every test of the client stand up Pinia. The auth store registers
 * itself here once at start-up.
 */
export interface SessionHooks {
  token: () => string | null
  /** Called on any 401 except from the sign-in call itself. */
  onUnauthorized: () => void
}

let session: SessionHooks | null = null

export function bindSession(hooks: SessionHooks | null): void {
  session = hooks
}

export async function apiRequest<T>(
  path: string,
  init: RequestInit = {},
  fetchImpl: typeof fetch = fetch,
): Promise<ApiSuccess<T>> {
  const headers = new Headers(init.headers)
  headers.set('Accept', 'application/json')
  // A FormData body (an upload) sets its own multipart type and boundary.
  if (init.body && !(init.body instanceof FormData) && !headers.has('Content-Type')) {
    headers.set('Content-Type', 'application/json')
  }
  const token = session?.token()
  if (token && !headers.has('Authorization')) {
    headers.set('Authorization', `Bearer ${token}`)
  }

  const response = await fetchImpl(`${BASE}${path}`, { ...init, headers })

  let body: unknown = null
  try {
    body = await response.json()
  } catch {
    // A non-JSON body (a proxy error page, an empty 502) is still a failure
    // the caller must see, not a parse exception.
  }

  // A wrong password on the sign-in form is also a 401, and must stay on the
  // form with its message rather than be treated as an expired session.
  if (response.status === 401 && token) {
    session?.onUnauthorized()
  }

  if (response.status === 204) {
    return { data: null as T, meta: {} }
  }

  if (!response.ok || (body !== null && typeof body === 'object' && 'error' in body)) {
    const failure = (body as ApiFailure | null)?.error
    throw new ApiError(
      response.status,
      failure?.code ?? 'http_error',
      failure?.message ?? `Request failed with status ${response.status}`,
      failure?.fieldErrors ?? {},
    )
  }

  return body as ApiSuccess<T>
}

/** A downloaded file: its bytes and the name the server gave it. */
export interface DownloadedFile {
  blob: Blob
  filename: string
}

/**
 * The file name from a `Content-Disposition` header: the UTF-8
 * `filename*` when there is one, else the plain `filename`.
 */
export function filenameOf(disposition: string | null, fallback = 'download'): string {
  if (!disposition) return fallback
  const encoded = /filename\*=UTF-8''([^;]+)/i.exec(disposition)
  if (encoded?.[1]) {
    try {
      return decodeURIComponent(encoded[1].trim())
    } catch {
      // A malformed encoding falls through to the plain name.
    }
  }
  const plain = /filename="([^"]*)"/i.exec(disposition)
  return plain?.[1] || fallback
}

/**
 * Fetch a file the API serves as an attachment. Sent with the bearer token,
 * which a plain link could not carry. A refusal comes back as JSON and is
 * thrown as an ApiError, as for any other call.
 */
export async function apiDownload(
  path: string,
  fetchImpl: typeof fetch = fetch,
): Promise<DownloadedFile> {
  const headers = new Headers()
  const token = session?.token()
  if (token) {
    headers.set('Authorization', `Bearer ${token}`)
  }

  const response = await fetchImpl(`${BASE}${path}`, { headers })

  if (response.status === 401 && token) {
    session?.onUnauthorized()
  }

  if (!response.ok) {
    let failure: ApiFailure['error'] | undefined
    try {
      failure = ((await response.json()) as ApiFailure | null)?.error
    } catch {
      // Not JSON: the status alone says what happened.
    }
    throw new ApiError(
      response.status,
      failure?.code ?? 'http_error',
      failure?.message ?? `Request failed with status ${response.status}`,
      failure?.fieldErrors ?? {},
    )
  }

  return {
    blob: await response.blob(),
    filename: filenameOf(response.headers.get('Content-Disposition')),
  }
}

/** Download a file the API serves and hand it to the browser to save. */
export async function saveDownload(path: string, fetchImpl: typeof fetch = fetch): Promise<void> {
  const got = await apiDownload(path, fetchImpl)
  const url = URL.createObjectURL(got.blob)
  const link = document.createElement('a')
  link.href = url
  link.download = got.filename
  document.body.appendChild(link)
  link.click()
  link.remove()
  setTimeout(() => URL.revokeObjectURL(url), 1000)
}

export const api = {
  get: <T>(path: string) => apiRequest<T>(path),
  post: <T>(path: string, payload: unknown) =>
    apiRequest<T>(path, { method: 'POST', body: JSON.stringify(payload) }),
  put: <T>(path: string, payload: unknown) =>
    apiRequest<T>(path, { method: 'PUT', body: JSON.stringify(payload) }),
  patch: <T>(path: string, payload: unknown) =>
    apiRequest<T>(path, { method: 'PATCH', body: JSON.stringify(payload) }),
  delete: <T>(path: string) => apiRequest<T>(path, { method: 'DELETE' }),
  /** A multipart POST: an upload with its fields. */
  upload: <T>(path: string, form: FormData) => apiRequest<T>(path, { method: 'POST', body: form }),
}
