import { api, saveDownload } from '@/api/client'
import type { LegalDocument, ScanStatus } from '@/modules/documents/api'
import type { Matter } from '@/modules/matters/api'

/**
 * What was said on a matter: emails, phone calls and file notes.
 *
 * An entry is never edited or deleted. One typed by hand is corrected by a new
 * entry that names it; one on the wrong matter is withdrawn, with a reason.
 */

export type CommunicationKind = 'email' | 'call' | 'file_note'
export type Direction = 'incoming' | 'outgoing'
export type PersonRole = 'from' | 'to' | 'cc' | 'bcc' | 'spoke_with' | 'present'

export const KIND_LABELS: Record<CommunicationKind, string> = {
  email: 'Email',
  call: 'Phone call',
  file_note: 'File note',
}

/** What the email form accepts; the server checks again, by reading the file. */
export const EMAIL_FILES = '.eml,.msg'

export interface Person {
  role: PersonRole
  name: string
  address: string
  contactId: number | ''
}

export interface CommunicationFile {
  id: number
  role: 'original' | 'attachment' | 'added'
  originalName: string
  /** False for an attachment that is only inside the original email. */
  isKept: boolean
  notKeptReason: string
  sizeBytes: number
  extension: string
  scanStatus: ScanStatus | ''
  documentId: number | ''
  addedByName: string
}

export interface Communication {
  id: number
  matterId: number
  kind: CommunicationKind
  source: 'typed' | 'imported'
  direction: Direction | ''
  /** On the firm's own clock: `yyyy-mm-dd HH:mm`. */
  occurredLocal: string
  subject: string
  /** On one entry. */
  body?: string
  /** In a list, instead of the body. */
  excerpt?: string
  durationMinutes: number | ''
  correctsCommunicationId: number | ''
  /** The entry that corrects this one, or 0. */
  correctedById: number
  recordedByUserId: number | ''
  recordedByName: string
  withdrawnAt: string
  withdrawnByName: string
  withdrawnReason: string
  canWithdraw: boolean
  /** Withdrawn, and this user may not read what it said. */
  isHidden: boolean
  participants: Person[]
  files: CommunicationFile[]
  version: number
}

export interface NewCommunication {
  matterId: number
  kind: CommunicationKind
  direction?: Direction
  /** `yyyy-mm-dd HH:mm` on the firm's own clock. */
  occurredAt: string
  subject: string
  body: string
  durationMinutes?: number | ''
  participants: Pick<Person, 'role' | 'name' | 'address' | 'contactId'>[]
  correctsId?: number
}

export interface CommunicationPage {
  items: Communication[]
  total: number
}

export const PAGE_SIZE = 10

export async function listCommunications(
  matterId: number,
  filters: { kind?: CommunicationKind | ''; q?: string } = {},
  page = 1,
): Promise<CommunicationPage> {
  const query = new URLSearchParams({
    matterId: String(matterId),
    page: String(page),
    perPage: String(PAGE_SIZE),
  })
  if (filters.kind) query.set('kind', filters.kind)
  if (filters.q?.trim()) query.set('q', filters.q.trim())
  const found = await api.get<Communication[]>(`/communications?${query}`)
  return { items: found.data, total: Number(found.meta.total) }
}

export const getCommunication = async (id: number) =>
  (await api.get<Communication>(`/communications/${id}`)).data

export const recordCommunication = async (input: NewCommunication) =>
  (await api.post<Communication>('/communications', input)).data

export async function saveEmail(matterId: number, file: File): Promise<Communication> {
  const form = new FormData()
  form.append('matterId', String(matterId))
  form.append('file', file)
  return (await api.upload<Communication>('/communication-emails', form)).data
}

export async function attachFile(id: number, file: File): Promise<Communication> {
  const form = new FormData()
  form.append('file', file)
  return (await api.upload<Communication>(`/communications/${id}/attach`, form)).data
}

export const withdrawCommunication = async (id: number, reason: string) =>
  (await api.post<Communication>(`/communications/${id}/withdraw`, { reason })).data

export const saveCommunicationFile = (fileId: number) =>
  saveDownload(`/communication-files/${fileId}`)

export const saveAsDocument = async (fileId: number) =>
  (await api.post<LegalDocument>(`/communication-files/${fileId}/document`, {})).data

// ---- what a screen shows ------------------------------------------------------------

/** "Email received", "Call made", "File note". */
export function headingOf(entry: Pick<Communication, 'kind' | 'direction'>): string {
  if (entry.kind === 'email')
    return entry.direction === 'outgoing' ? 'Email sent' : 'Email received'
  if (entry.kind === 'call') return entry.direction === 'outgoing' ? 'Call made' : 'Call received'
  return KIND_LABELS.file_note
}

export const iconOf: Record<CommunicationKind, string> = {
  email: 'pi pi-envelope',
  call: 'pi pi-phone',
  file_note: 'pi pi-pencil',
}

/** A person as a screen names them: "Ann Lee (ann@example.test)", or whichever half is known. */
export function personLabel(one: Pick<Person, 'name' | 'address'>): string {
  if (!one.name) return one.address
  return one.address ? `${one.name} (${one.address})` : one.name
}

/** The people in one line for a list: the first two, then how many more. */
export function peopleLine(people: Person[]): string {
  const from = people.filter((p) => p.role === 'from')
  const others = people.filter((p) => p.role !== 'from')
  const names = (list: Person[]) => {
    const shown = list.slice(0, 2).map((p) => p.name || p.address)
    return shown.join(', ') + (list.length > 2 ? ` and ${list.length - 2} more` : '')
  }
  if (from.length && others.length) return `${names(from)} to ${names(others)}`
  return names(people)
}

/** The matter's own people, to choose from: its clients first, then the others on it. */
export function peopleOf(matter: Pick<Matter, 'clients' | 'participants'>) {
  const seen = new Map<number, string>()
  for (const one of [...matter.clients, ...matter.participants]) {
    if (!seen.has(one.contactId)) seen.set(one.contactId, one.name)
  }
  return [...seen].map(([contactId, name]) => ({ contactId, name }))
}

/**
 * What someone typed or picked, as a person: one of the matter's own people
 * when the name matches just one of them, "Ann Lee <ann@example.test>", an
 * address alone, or a name. Nothing for an empty box.
 */
export function personFrom(
  typed: string,
  role: PersonRole,
  known: { contactId: number; name: string }[],
): Person | null {
  const text = typed.trim()
  if (!text) return null

  const both = /^(.*?)\s*<([^<>\s]+@[^<>\s]+)>$/.exec(text)
  const address = both?.[2] ?? (/^\S+@\S+$/.test(text) ? text : '')
  const name = both ? (both[1] ?? '').replace(/^"|"$/g, '') : address ? '' : text
  const matches = known.filter((k) => name && k.name.toLowerCase() === name.toLowerCase())

  return { role, name, address, contactId: matches.length === 1 ? matches[0]!.contactId : '' }
}

/** The other way about, to fill a box with someone already recorded. */
export const typedAs = (one: Pick<Person, 'name' | 'address'>): string =>
  one.name && one.address ? `${one.name} <${one.address}>` : one.name || one.address

/** A date on this computer's clock as the date and time box wants it. */
export function forTimeBox(when: Date = new Date()): string {
  const two = (n: number) => String(n).padStart(2, '0')
  return (
    `${when.getFullYear()}-${two(when.getMonth() + 1)}-${two(when.getDate())}` +
    `T${two(when.getHours())}:${two(when.getMinutes())}`
  )
}
