import { api, saveDownload } from '@/api/client'
import type { PageMeta, User } from '@/api/types'

export interface Role {
  id: number
  name: string
  slug: string
  description: string
  permissions: string[]
  userCount: number
  /** The owner role: cannot be deleted, permissions not editable. */
  protected: boolean
  version: number
}

export interface Permission {
  id: number
  slug: string
  name: string
  description: string
  group: string
}

export interface FirmDomain {
  domain: string
  isPrimary: boolean
  isActive: boolean
}

export interface Firm {
  id: number
  name: string
  slug: string
  status: string
  timezone: string
  locale: string
  version: number
  domains: FirmDomain[]
}

export interface UserInput {
  name: string
  email: string
  status?: 'active' | 'inactive'
  /** Omit or leave empty on an update to keep the current password. */
  password?: string
  roleIds: number[]
  /** The version the edit was made against; omitted on a create. */
  version?: number
}

export interface RoleInput {
  name: string
  description: string
  /** Omitted for the owner role, whose set the API will not edit. */
  permissions?: string[]
  /** The version the edit was made against; omitted on a create. */
  version?: number
}

export type FirmInput = Pick<Firm, 'name' | 'timezone' | 'locale'> & { version?: number }

export async function listUsers(
  page = 1,
  perPage = 25,
): Promise<{ items: User[]; meta: PageMeta }> {
  const res = await api.get<User[]>(`/users?page=${page}&perPage=${perPage}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}

export const createUser = async (input: UserInput) => (await api.post<User>('/users', input)).data

export async function updateUser(id: number, input: UserInput): Promise<User> {
  const body: Partial<UserInput> = { ...input }
  if (!body.password) delete body.password
  return (await api.patch<User>(`/users/${id}`, body)).data
}

export const listRoles = async () => (await api.get<Role[]>('/roles')).data
export const createRole = async (input: RoleInput) => (await api.post<Role>('/roles', input)).data
export const updateRole = async (id: number, input: RoleInput) =>
  (await api.patch<Role>(`/roles/${id}`, input)).data
export const deleteRole = async (id: number) => {
  await api.delete<null>(`/roles/${id}`)
}

export const listPermissions = async () => (await api.get<Permission[]>('/permissions')).data

export const resetTwoStep = async (id: number) =>
  (await api.post<User>(`/users/${id}/reset-two-step`, {})).data

export interface SecuritySettings {
  requireTwoStep: boolean
  /** A sign-in unused this long is ended. */
  idleMinutes: number
  idleRange: { min: number; max: number }
}

export const getSecuritySettings = async () =>
  (await api.get<SecuritySettings>('/security-settings')).data
export const saveSecuritySettings = async (
  input: Partial<Pick<SecuritySettings, 'requireTwoStep' | 'idleMinutes'>>,
) =>
  (await api.put<SecuritySettings>('/security-settings', input)).data

export interface FirmExport {
  id: number
  status: 'pending' | 'running' | 'ready' | 'failed' | 'expired'
  requestedBy: number
  isMine: boolean
  /** Only the person who asked, and only while it is ready. */
  canDownload: boolean
  sizeBytes: number
  summary: { tables?: Record<string, number>; files?: Record<string, number> }
  error: string
  createdAt: string
  completedAt: string
  expiresAt: string
}

export const listFirmExports = async () => (await api.get<FirmExport[]>('/firm-exports')).data
export const startFirmExport = async () => (await api.post<FirmExport>('/firm-exports', {})).data
export const downloadFirmExport = (id: number) => saveDownload(`/firm-export-files/${id}`)

export const getFirm = async () => (await api.get<Firm>('/firm')).data
export const updateFirm = async (input: FirmInput) => (await api.patch<Firm>('/firm', input)).data

// ---- firm structure: offices, departments, job titles ---------------------

/** Fields every reference list shares; offices add their address. */
export interface ReferenceRecord {
  id: number
  name: string
  isActive: boolean
  version: number
  description?: string
  code?: string
  street?: string
  suburb?: string
  state?: string
  postcode?: string
  phone?: string
  email?: string
}

/** The three lists, by the path the API serves them on. */
export type ReferenceKind = 'offices' | 'departments' | 'job-titles'

export type ReferenceInput = Partial<Omit<ReferenceRecord, 'id'>>

export const listReference = async (kind: ReferenceKind) =>
  (await api.get<ReferenceRecord[]>(`/${kind}`)).data
export const createReference = async (kind: ReferenceKind, input: ReferenceInput) =>
  (await api.post<ReferenceRecord>(`/${kind}`, input)).data
export const updateReference = async (kind: ReferenceKind, id: number, input: ReferenceInput) =>
  (await api.patch<ReferenceRecord>(`/${kind}/${id}`, input)).data
export const deleteReference = async (kind: ReferenceKind, id: number) => {
  await api.delete<null>(`/${kind}/${id}`)
}

// ---- staff ------------------------------------------------------------------

export interface PractisingCertificate {
  id: number
  staffId: number
  jurisdiction: string
  category: string
  certificateNumber: string
  conditions: string
  /** yyyy-mm-dd */
  validFrom: string
  validTo: string
  version: number
}

export interface StaffMember {
  id: number
  displayName: string
  firstName: string
  lastName: string
  preferredName: string
  initials: string
  email: string
  phone: string
  isFeeEarner: boolean
  status: 'active' | 'inactive'
  /** yyyy-mm-dd, or empty */
  startedOn: string
  endedOn: string
  jobTitleId: number | ''
  userId: number | ''
  jobTitle: { id: number; name: string } | ''
  user: { id: number; name: string; email: string } | ''
  offices: { id: number; name: string; isPrimary: boolean }[]
  departments: { id: number; name: string }[]
  /** On GET /staff/:id only. */
  certificates?: PractisingCertificate[]
  version: number
}

export interface StaffInput {
  firstName: string
  lastName: string
  preferredName: string
  initials: string
  email: string
  phone: string
  isFeeEarner: boolean
  status: 'active' | 'inactive'
  startedOn: string
  endedOn: string
  /** 0 for none. */
  jobTitleId: number
  userId: number
  officeIds: number[]
  primaryOfficeId: number
  departmentIds: number[]
  version?: number
}

export type CertificateInput = Omit<PractisingCertificate, 'id' | 'version' | 'staffId'> & {
  staffId?: number
  version?: number
}

export async function listStaff(
  page = 1,
  perPage = 25,
): Promise<{ items: StaffMember[]; meta: PageMeta }> {
  const res = await api.get<StaffMember[]>(`/staff?page=${page}&perPage=${perPage}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}
export const getStaff = async (id: number) => (await api.get<StaffMember>(`/staff/${id}`)).data
export const createStaff = async (input: StaffInput) =>
  (await api.post<StaffMember>('/staff', input)).data
export const updateStaff = async (id: number, input: StaffInput) =>
  (await api.patch<StaffMember>(`/staff/${id}`, input)).data

export const createCertificate = async (input: CertificateInput) =>
  (await api.post<PractisingCertificate>('/practising-certificates', input)).data
export const updateCertificate = async (id: number, input: CertificateInput) =>
  (await api.patch<PractisingCertificate>(`/practising-certificates/${id}`, input)).data

/** A practising certificate or identity check this person should renew or have renewed. */
export interface Renewal {
  source: string
  heading: string
  title: string
  when: string
  context: string
  /** Where to deal with it, in this app. */
  path: string
  overdue: boolean
}

export const listRenewals = async () => (await api.get<Renewal[]>('/renewals')).data

/** One entry in the change log: who did what to which record. */
export interface Change {
  id: number
  /** UTC. */
  madeAt: string
  /** 0 once the user has been deleted. */
  userId: number
  userName: string
  /** The integration's token, or empty for someone using the app. */
  tokenName: string
  action: string
  resourceType: string
  resourceId: number
  title: string
  changedFields: string[]
}

export interface ChangeDetail extends Change {
  before: Record<string, unknown>
  after: Record<string, unknown>
}

export interface ChangeFilters {
  userId?: number | null
  resourceType?: string | null
  action?: string | null
  from?: string
  to?: string
}

export interface ChangeChoices {
  people: { id: number; name: string }[]
  types: string[]
  /** The firm's own; `from` and `to` are days in it. */
  timezone: string
  /** An ethical wall keeps some entries from this user. */
  limited: boolean
}

export async function listChanges(
  filters: ChangeFilters,
  page = 1,
  perPage = 25,
): Promise<{ items: Change[]; meta: PageMeta }> {
  const query = new URLSearchParams({ page: String(page), perPage: String(perPage) })
  for (const [name, value] of Object.entries(filters)) {
    if (value) query.set(name, String(value))
  }
  const res = await api.get<Change[]>(`/change-log?${query}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}
export const getChange = async (id: number) =>
  (await api.get<ChangeDetail>(`/change-log/${id}`)).data
export const changeChoices = async () => (await api.get<ChangeChoices>('/change-log-choices')).data
