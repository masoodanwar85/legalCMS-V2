import { api } from '@/api/client'
import type { PageMeta } from '@/api/types'

export type ContactKind = 'individual' | 'organisation'

export interface Individual {
  title: string
  givenNames: string
  middleNames: string
  familyName: string
  preferredName: string
  /** yyyy-mm-dd, or empty. */
  dateOfBirth: string
  dateOfDeath: string
  occupation: string
}

export interface Organisation {
  legalName: string
  tradingName: string
  organisationType: string
  /** Digits only. */
  abn: string
  acn: string
}

export interface Address {
  kind: string
  line1: string
  line2: string
  suburb: string
  state: string
  postcode: string
  country: string
  isPrimary: boolean
}

export interface Email {
  kind: string
  email: string
  isPrimary: boolean
}

export interface Phone {
  kind: string
  number: string
  isPrimary: boolean
}

/** The client record of a contact, if it is one. Empty object when not. */
export interface ClientSummary {
  id?: number
  clientNumber?: string
  status?: 'active' | 'former'
}

export interface ContactSummary {
  id: number
  kind: ContactKind
  displayName: string
  sortName: string
  status: 'active' | 'archived'
  notes: string
  version: number
  primaryEmail: string
  primaryPhone: string
  client: ClientSummary
}

export interface Relationship {
  id: number
  contactId: number
  contactName: string
  relatedContactId: number
  relatedContactName: string
  relationship: string
  description: string
}

export interface Contact extends Omit<ContactSummary, 'primaryEmail' | 'primaryPhone'> {
  individual?: Individual
  organisation?: Organisation
  addresses: Address[]
  emails: Email[]
  phones: Phone[]
  aliases: string[]
  previousNames: string[]
  relationships: Relationship[]
  /** Duplicates merged into this contact, oldest first. */
  mergedFrom: MergedContact[]
}

export interface MergedContact {
  name: string
  /** Empty unless its client record went too. */
  clientNumber: string
  mergedBy: string
  mergedAt: string
}

/** What is kept about a person, in the order it is asked for and shown. */
export const INDIVIDUAL_FIELDS: { key: keyof Individual; label: string; placeholder?: string }[] = [
  { key: 'title', label: 'Title' },
  { key: 'givenNames', label: 'Given names' },
  { key: 'middleNames', label: 'Middle names' },
  { key: 'familyName', label: 'Family name' },
  { key: 'preferredName', label: 'Known as' },
  { key: 'dateOfBirth', label: 'Date of birth', placeholder: 'yyyy-mm-dd' },
  { key: 'dateOfDeath', label: 'Date of death', placeholder: 'yyyy-mm-dd' },
  { key: 'occupation', label: 'Occupation' },
]

export interface ContactInput {
  kind?: ContactKind
  individual?: Partial<Individual>
  organisation?: Partial<Organisation>
  status?: string
  notes?: string
  addresses?: Partial<Address>[]
  emails?: Partial<Email>[]
  phones?: Partial<Phone>[]
  aliases?: string[]
  version?: number
}

export interface ContactFilters {
  q?: string
  kind?: string
  status?: string
}

function query(params: Record<string, string | number | undefined>): string {
  const parts = Object.entries(params)
    .filter(([, value]) => value !== undefined && value !== '')
    .map(([key, value]) => `${key}=${encodeURIComponent(String(value))}`)
  return parts.length ? `?${parts.join('&')}` : ''
}

export async function listContacts(
  filters: ContactFilters,
  page = 1,
  perPage = 25,
): Promise<{ items: ContactSummary[]; meta: PageMeta }> {
  const res = await api.get<ContactSummary[]>(`/contacts${query({ ...filters, page, perPage })}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}
export const getContact = async (id: number) => (await api.get<Contact>(`/contacts/${id}`)).data
export const createContact = async (input: ContactInput) =>
  (await api.post<Contact>('/contacts', input)).data
export const updateContact = async (id: number, input: ContactInput) =>
  (await api.patch<Contact>(`/contacts/${id}`, input)).data
export const deleteContact = async (id: number) => {
  await api.delete<null>(`/contacts/${id}`)
}

// ---- duplicates ---------------------------------------------------------------

export interface DuplicatePair {
  /** The same ABN or ACN, or only the same name. */
  reason: 'number' | 'name'
  contacts: [Contact, Contact]
}

/** What a merge would do, before it is done. */
export interface MergePlan {
  keep: Contact
  gone: Contact
  /** The kept contact as it would be. Empty when the two cannot be compared. */
  result: Partial<ContactInput>
  refusals: string[]
}

export const listDuplicates = async () =>
  (await api.get<{ pairs: DuplicatePair[]; more: boolean }>('/contact-duplicates')).data
export const planMerge = async (keepId: number, goneId: number) =>
  (await api.get<MergePlan>(`/contact-merges${query({ keepId, goneId })}`)).data
/** Cannot be undone. The versions are the ones compared, so a change since is refused. */
export const mergeContacts = async (keep: Contact, gone: Contact) =>
  (
    await api.post<Contact>('/contact-merges', {
      keepId: keep.id,
      goneId: gone.id,
      keepVersion: keep.version,
      goneVersion: gone.version,
    })
  ).data

// ---- relationships ------------------------------------------------------------

export const RELATIONSHIPS = [
  'spouse',
  'domestic_partner',
  'parent',
  'child',
  'sibling',
  'relative',
  'director',
  'secretary',
  'shareholder',
  'partner',
  'employee',
  'trustee',
  'attorney',
  'guardian',
  'executor',
  'other',
] as const

export const labelOfRelationship = (value: string) =>
  value.replace(/_/g, ' ').replace(/^./, (c) => c.toUpperCase())

/**
 * A relationship as read from one contact's page: "Spouse of Sam Sample" when
 * this contact is the subject, "Sam Sample is director" (of this contact) when
 * it is the other side.
 */
export function describeRelationship(rel: Relationship, viewedId: number): string {
  const what =
    rel.relationship === 'other' && rel.description
      ? rel.description
      : labelOfRelationship(rel.relationship)
  return rel.contactId === viewedId
    ? `${what} of ${rel.relatedContactName}`
    : `${rel.contactName} is ${what.toLowerCase()}`
}

export interface RelationshipInput {
  contactId: number
  relatedContactId: number
  relationship: string
  description?: string
}

export const createRelationship = async (input: RelationshipInput) =>
  (await api.post<Relationship>('/contact-relationships', input)).data
export const deleteRelationship = async (id: number) => {
  await api.delete<null>(`/contact-relationships/${id}`)
}

// ---- clients --------------------------------------------------------------------

export interface Client {
  id: number
  contactId: number
  clientNumber: string
  status: 'active' | 'former'
  openedOn: string
  closedOn: string
  notes: string
  version: number
  contactName?: string
  contactKind?: ContactKind
}

export interface ClientInput {
  contactId?: number
  clientNumber?: string
  openedOn?: string
  closedOn?: string
  status?: string
  notes?: string
  version?: number
}

export async function listClients(
  filters: { q?: string; status?: string },
  page = 1,
  perPage = 25,
): Promise<{ items: Client[]; meta: PageMeta }> {
  const res = await api.get<Client[]>(`/clients${query({ ...filters, page, perPage })}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}
export const getClient = async (id: number) => (await api.get<Client>(`/clients/${id}`)).data
export const createClient = async (input: ClientInput) =>
  (await api.post<Client>('/clients', input)).data
export const updateClient = async (id: number, input: ClientInput) =>
  (await api.patch<Client>(`/clients/${id}`, input)).data
