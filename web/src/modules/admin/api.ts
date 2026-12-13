import { api } from '@/api/client'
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
  domains: FirmDomain[]
}

export interface UserInput {
  name: string
  email: string
  status?: 'active' | 'inactive'
  /** Omit or leave empty on an update to keep the current password. */
  password?: string
  roleIds: number[]
}

export interface RoleInput {
  name: string
  description: string
  /** Omitted for the owner role, whose set the API will not edit. */
  permissions?: string[]
}

export type FirmInput = Pick<Firm, 'name' | 'timezone' | 'locale'>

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

export const getFirm = async () => (await api.get<Firm>('/firm')).data
export const updateFirm = async (input: FirmInput) => (await api.patch<Firm>('/firm', input)).data
