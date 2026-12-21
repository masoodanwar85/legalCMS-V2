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
  /** Present on /users responses. */
  twoStepEnabled?: boolean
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
  /** Only when two-step was just set up while signing in. Shown once. */
  recoveryCodes?: string[]
}

/**
 * The password was right, and a second step comes before any token:
 * a code (`two_step`), or setting two-step up because the firm requires it.
 */
export interface SecondStep {
  twoStep: 'two_step' | 'setup'
  challenge: string
  expiresAt: string
}

export type SignInResponse = SignInResult | SecondStep

/** A new two-step secret: the text, and the otpauth:// address for the QR code. */
export interface TwoStepSecret {
  secret: string
  uri: string
}

export interface TwoStepStatus {
  enabled: boolean
  required: boolean
  /** False when the server has no encryption key, so it cannot be turned on. */
  available: boolean
  recoveryCodesLeft: number
}

export interface Me {
  user: User
  permissions: string[]
  firm: FirmSummary
  /** The firm's idle limit: the app warns a minute before and signs out at it. */
  idleMinutes: number
}

export interface PageMeta {
  total: number
  perPage: number
  totalPages: number
  page: number
  hasNext: boolean
}
