/** Shapes the Core API returns. Feature modules keep theirs in their own api.ts. */

export interface RoleRef {
  id: number
  name: string
  slug: string
}

export interface User {
  id: number
  firmId: number | ''
  isSuperAdmin: boolean
  name: string
  email: string
  status: 'active' | 'inactive'
  /** Sent back on an update; a newer one on the server means a 409 `stale`. */
  version: number
  createdAt: string
  updatedAt: string
  /** Present on /users responses, absent on /auth/me. */
  roles?: RoleRef[]
}

export interface FirmSummary {
  name: string
  slug: string
}

export interface SignInResult {
  user: User
  permissions: string[]
  token: string
  expiresAt: string
}

export interface Me {
  user: User
  permissions: string[]
  firm: FirmSummary
}

export interface PageMeta {
  total: number
  perPage: number
  totalPages: number
  page: number
  hasNext: boolean
}
