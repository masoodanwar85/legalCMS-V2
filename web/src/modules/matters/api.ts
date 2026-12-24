import { api } from '@/api/client'
import type { PageMeta } from '@/api/types'

/**
 * Matters: the matter itself, its clients, team, other participants,
 * related matters, timeline and ethical walls, and the firm's matter setup
 * (stages, groups and custom fields).
 */

// ---- matters ----------------------------------------------------------------------

export type MatterStatus = 'open' | 'on_hold' | 'closed'
export const STATUSES: MatterStatus[] = ['open', 'on_hold', 'closed']

export type TeamRole = 'responsible' | 'supervisor' | 'lawyer' | 'paralegal' | 'assistant' | 'other'
export const TEAM_ROLES: TeamRole[] = [
  'responsible',
  'supervisor',
  'lawyer',
  'paralegal',
  'assistant',
  'other',
]

export type ParticipantRole =
  | 'other_party'
  | 'other_party_solicitor'
  | 'barrister'
  | 'expert'
  | 'witness'
  | 'beneficiary'
  | 'executor'
  | 'agent'
  | 'referrer'
  | 'other'
export const PARTICIPANT_ROLES: ParticipantRole[] = [
  'other_party',
  'other_party_solicitor',
  'barrister',
  'expert',
  'witness',
  'beneficiary',
  'executor',
  'agent',
  'referrer',
  'other',
]

export type FieldType = 'text' | 'number' | 'date' | 'yes_no' | 'choice'
export const FIELD_TYPES: FieldType[] = ['text', 'number', 'date', 'yes_no', 'choice']

export interface MatterSummary {
  id: number
  matterNumber: string
  title: string
  status: MatterStatus
  openedOn: string
  restricted: boolean
  stageName: string
  typeName: string
  responsibleName: string
  clientNames: string
}

export interface MatterHeadline {
  id: number
  matterNumber: string
  title: string
  status: MatterStatus
}

export interface RelatedMatter extends MatterHeadline {
  linkId: number
  note: string
}

export interface MatterClient {
  id: number
  clientId: number
  clientNumber: string
  clientStatus: string
  contactId: number
  name: string
  kind: string
  isPrimary: boolean
}

export interface Participant {
  id: number
  contactId: number
  name: string
  kind: string
  role: ParticipantRole
  description: string
  reference: string
}

export interface TeamMember {
  id: number
  staffId: number
  name: string
  role: TeamRole
  userId: number | ''
  status: string
}

export interface CustomFieldValue {
  fieldId: number
  fieldKey: string
  label: string
  fieldType: FieldType
  choices: string[]
  isRequired: boolean
  value: string
}

export interface TimelineEntry {
  id: number
  occurredAt: string
  kind: string
  summary: string
  body: string
  userName: string
}

export interface Matter {
  id: number
  matterNumber: string
  title: string
  description: string
  practiceAreaId: number | ''
  matterTypeId: number | ''
  matterSubtypeId: number | ''
  jurisdictionId: number | ''
  status: MatterStatus
  stageId: number | ''
  parentMatterId: number | ''
  matterGroupId: number | ''
  enquiryId: number | ''
  /** `import`: brought in from the firm's old records, so no conflict check is held. */
  origin: 'enquiry' | 'import'
  responsibleStaffId: number | ''
  openedOn: string
  closedOn: string
  restricted: boolean
  version: number
  parent: MatterHeadline | Record<string, never>
  children: MatterHeadline[]
  related: RelatedMatter[]
  clients: MatterClient[]
  participants: Participant[]
  team: TeamMember[]
  customFields: CustomFieldValue[]
  stageName: string
  typeName: string
  areaName: string
  groupName: string
  timeline: TimelineEntry[]
}

export interface MatterInput {
  enquiryId?: number
  title?: string
  description?: string
  practiceAreaId?: number
  matterTypeId?: number
  matterSubtypeId?: number
  jurisdictionId?: number
  stageId?: number
  parentMatterId?: number
  matterGroupId?: number
  responsibleStaffId?: number
  openedOn?: string
  status?: MatterStatus
  restricted?: boolean
  customFields?: Record<string, string>
  version?: number
}

export interface MatterFilters {
  q?: string
  status?: string
  clientId?: number
  staffId?: number
}

function query(params: Record<string, string | number | undefined>): string {
  const parts = Object.entries(params)
    .filter(([, value]) => value !== undefined && value !== '')
    .map(([key, value]) => `${key}=${encodeURIComponent(String(value))}`)
  return parts.length ? `?${parts.join('&')}` : ''
}

export async function listMatters(
  filters: MatterFilters,
  page = 1,
  perPage = 25,
): Promise<{ items: MatterSummary[]; meta: PageMeta }> {
  const res = await api.get<MatterSummary[]>(`/matters${query({ ...filters, page, perPage })}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}
export const getMatter = async (id: number) => (await api.get<Matter>(`/matters/${id}`)).data
export const openMatter = async (input: MatterInput) =>
  (await api.post<Matter>('/matters', input)).data
export const updateMatter = async (id: number, input: MatterInput) =>
  (await api.patch<Matter>(`/matters/${id}`, input)).data
export const setRestricted = async (id: number, restricted: boolean, version: number) =>
  (await api.post<Matter>(`/matters/${id}/${restricted ? 'restrict' : 'unrestrict'}`, { version }))
    .data

// ---- the people and links on a matter ------------------------------------------------

export const addMatterClient = async (matterId: number, clientId: number, isPrimary = false) =>
  (await api.post<MatterClient[]>('/matter-clients', { matterId, clientId, isPrimary })).data
export const removeMatterClient = async (id: number) => {
  await api.delete<null>(`/matter-clients/${id}`)
}

export const addParticipant = async (input: {
  matterId: number
  contactId: number
  role: ParticipantRole
  description?: string
  reference?: string
}) => (await api.post<Participant[]>('/matter-participants', input)).data
export const removeParticipant = async (id: number) => {
  await api.delete<null>(`/matter-participants/${id}`)
}

export const addTeamMember = async (matterId: number, staffId: number, role: TeamRole) =>
  (await api.post<TeamMember[]>('/matter-team-members', { matterId, staffId, role })).data
export const changeTeamRole = async (id: number, role: TeamRole) =>
  (await api.patch<TeamMember[]>(`/matter-team-members/${id}`, { role })).data
export const removeTeamMember = async (id: number) => {
  await api.delete<null>(`/matter-team-members/${id}`)
}

export const addRelatedMatter = async (matterId: number, relatedMatterId: number, note = '') =>
  (await api.post<unknown>('/matter-relationships', { matterId, relatedMatterId, note })).data
export const removeRelatedMatter = async (id: number) => {
  await api.delete<null>(`/matter-relationships/${id}`)
}

export async function listTimeline(
  matterId: number,
  page = 1,
  perPage = 25,
): Promise<{ items: TimelineEntry[]; meta: PageMeta }> {
  const res = await api.get<TimelineEntry[]>(`/matter-events${query({ matterId, page, perPage })}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}
export const addNote = async (matterId: number, summary: string, body = '') =>
  (await api.post<TimelineEntry>('/matter-events', { matterId, summary, body })).data

// ---- ethical walls ----------------------------------------------------------------

export type Access = 'allow' | 'deny'

export interface AccessEntry {
  id: number
  userId: number
  userName: string
  access: Access
  reason: string
  recordedBy: string
  recordedAt: string
}

export const listAccess = async (matterId: number) =>
  (await api.get<AccessEntry[]>(`/matter-access?matterId=${matterId}`)).data
export const putAccess = async (input: {
  matterId: number
  userId: number
  access: Access
  reason?: string
}) => (await api.post<AccessEntry[]>('/matter-access', input)).data
export const removeAccess = async (id: number) => {
  await api.delete<null>(`/matter-access/${id}`)
}

// ---- engagements and instructions -------------------------------------------------------

export type EngagementStatus = 'draft' | 'partly_accepted' | 'accepted' | 'superseded' | 'ended'

export type AcceptanceMethod =
  'signed' | 'electronic_signature' | 'email' | 'in_person' | 'phone' | 'other'
export const ACCEPTANCE_METHODS: AcceptanceMethod[] = [
  'signed',
  'electronic_signature',
  'email',
  'in_person',
  'phone',
  'other',
]

export interface EngagementAcceptance {
  id: number
  clientId: number
  clientName: string
  acceptedOn: string
  acceptanceMethod: AcceptanceMethod
  acceptedByName: string
  authorityNote: string
  evidenceNote: string
  recordedByName: string
}

export interface Engagement {
  id: number
  version: number
  title: string
  scope: string
  exclusions: string
  status: EngagementStatus
  replacesEngagementId: number | ''
  endedOn: string
  endedReason: string
  createdByName: string
  createdAt: string
  matters: MatterHeadline[]
  acceptances: EngagementAcceptance[]
  outstanding: { clientId: number; name: string }[]
}

export interface EngagementInput {
  matterIds: number[]
  title: string
  scope: string
  exclusions: string
}

export const listEngagements = async (matterId: number) =>
  (await api.get<Engagement[]>(`/engagements?matterId=${matterId}`)).data
export const createEngagement = async (
  input: EngagementInput & { replacesEngagementId?: number },
) => (await api.post<Engagement>('/engagements', input)).data
export const updateEngagement = async (id: number, input: EngagementInput & { version: number }) =>
  (await api.patch<Engagement>(`/engagements/${id}`, input)).data
export const acceptEngagement = async (
  id: number,
  input: {
    clientId: number
    acceptedOn: string
    acceptanceMethod: AcceptanceMethod
    acceptedByName: string
    authorityNote: string
    evidenceNote: string
    version: number
  },
) => (await api.post<Engagement>(`/engagements/${id}/accept`, input)).data
export const finishEngagement = async (id: number, reason: string, version: number) =>
  (await api.post<Engagement>(`/engagements/${id}/finish`, { reason, version })).data

export type GivenHow = 'in_person' | 'phone' | 'video' | 'email' | 'letter' | 'other'
export const GIVEN_HOW: GivenHow[] = ['in_person', 'phone', 'video', 'email', 'letter', 'other']

export interface Instruction {
  id: number
  clientId: number
  clientName: string
  givenOn: string
  givenHow: GivenHow
  instruction: string
  givenByName: string
  authorityNote: string
  supersedesInstructionId: number | ''
  supersededById: number | ''
  recordedByName: string
  createdAt: string
}

export const listInstructions = async (matterId: number) =>
  (await api.get<Instruction[]>(`/instructions?matterId=${matterId}`)).data
export const recordInstruction = async (input: {
  matterId: number
  clientId: number
  givenOn: string
  givenHow: GivenHow
  instruction: string
  givenByName: string
  authorityNote: string
  supersedesInstructionId?: number
}) => (await api.post<Instruction>('/instructions', input)).data

// ---- closing and reopening ----------------------------------------------------------

export interface ClosureCheck {
  checkKey: string
  label: string
  result: 'clear' | 'attention' | 'confirm'
  detail: string
  note: string
  notedByName: string
}

export interface ClosureRequest {
  id: number
  version: number
  matterId: number
  status: 'open' | 'closed' | 'cancelled'
  outcome: string
  requestedByName: string
  createdAt: string
  decidedAt: string
  decidedByName: string
  cancelledReason: string
  canClose: boolean
  checks: ClosureCheck[]
}

export interface ClosureCycle {
  cycleNumber: number
  closedOn: string
  closedByName: string
  reopenedOn: string
  reopenedByName: string
  reopenedReason: string
  /** Empty for a matter closed before closings were recorded. */
  request: ClosureRequest | Record<string, never>
}

export interface MatterClosures {
  /** The closing under way, or empty. */
  current: ClosureRequest | Record<string, never>
  cycles: ClosureCycle[]
}

export const getClosures = async (matterId: number) =>
  (await api.get<MatterClosures>(`/matter-closures?matterId=${matterId}`)).data
export const startClosing = async (matterId: number, outcome: string) =>
  (await api.post<ClosureRequest>('/matter-closures', { matterId, outcome })).data
export const recheckClosing = async (id: number) =>
  (await api.post<ClosureRequest>(`/matter-closures/${id}/recheck`, {})).data
export const explainCheck = async (id: number, checkKey: string, note: string, version: number) =>
  (await api.post<ClosureRequest>(`/matter-closures/${id}/explain`, { checkKey, note, version }))
    .data
export const cancelClosing = async (id: number, reason: string) =>
  (await api.post<ClosureRequest>(`/matter-closures/${id}/cancel`, { reason })).data
export const closeMatter = async (id: number, version: number) =>
  (await api.post<ClosureRequest>(`/matter-closures/${id}/close`, { version })).data
export const reopenMatter = async (matterId: number, reason: string, version: number) =>
  (await api.post<Matter>(`/matters/${matterId}/reopen`, { reason, version })).data

/** The closing in a reply that uses {} for "none". */
export const closingOf = (found: ClosureRequest | Record<string, never>): ClosureRequest | null =>
  'id' in found ? (found as ClosureRequest) : null

/**
 * The note shown beside each check after a reload: what the person was typing
 * is kept, unless the finding it explained has changed.
 */
export function notesAfterReload(
  before: ClosureCheck[],
  typed: Record<string, string>,
  fresh: ClosureCheck[],
): Record<string, string> {
  return Object.fromEntries(
    fresh.map((check) => {
      const was = before.find((b) => b.checkKey === check.checkKey)
      const draft = typed[check.checkKey]
      const keep =
        was !== undefined &&
        draft !== undefined &&
        draft !== was.note &&
        was.result === check.result &&
        was.detail === check.detail
      return [check.checkKey, keep ? draft : check.note]
    }),
  )
}

// ---- setup: stages, groups, custom fields ---------------------------------------------

export interface Stage {
  id: number
  matterTypeId: number | ''
  name: string
  sortOrder: number
  isActive: boolean
  version: number
}

export interface MatterGroup {
  id: number
  name: string
  description: string
  version: number
}

export interface CustomField {
  id: number
  matterTypeId: number | ''
  fieldKey: string
  label: string
  fieldType: FieldType
  /** The API stores the list as JSON text. */
  choices: string | string[]
  isRequired: boolean
  sortOrder: number
  isActive: boolean
  version: number
}

export type SetupKind =
  'matter-stages' | 'matter-groups' | 'matter-custom-fields' | 'retention-rules'

export const listSetup = async <T>(kind: SetupKind) => (await api.get<T[]>(`/${kind}`)).data
export const createSetup = async <T>(kind: SetupKind, input: Record<string, unknown>) =>
  (await api.post<T>(`/${kind}`, input)).data
export const updateSetup = async <T>(kind: SetupKind, id: number, input: Record<string, unknown>) =>
  (await api.patch<T>(`/${kind}/${id}`, input)).data
export const deleteSetup = async (kind: SetupKind, id: number) => {
  await api.delete<null>(`/${kind}/${id}`)
}

// ---- keeping closed files ------------------------------------------------------------

/** How long files are kept: those of one matter type, or ('') of every other. */
export interface RetentionRule {
  id: number
  version: number
  matterTypeId: number | ''
  /** Empty for permanent. */
  years: number | ''
  source: string
}

export type RecordState = 'held' | 'ended' | 'keeping' | 'permanent' | 'no_period' | 'open'

export interface RecordSummary {
  matterId: number
  matterNumber: string
  title: string
  typeName: string
  closedOn: string
  state: RecordState
  years: number | ''
  keepUntil: string
  source: string
}

export interface LegalHold {
  id: number
  version: number
  reason: string
  placedByName: string
  createdAt: string
  releasedAt: string
  releasedByName: string
  releaseReason: string
}

export type MatterRecord = RecordSummary & { holds: LegalHold[] }

export async function listRecords(
  state: RecordState | '',
  page = 1,
  perPage = 25,
): Promise<{ items: RecordSummary[]; meta: PageMeta }> {
  const res = await api.get<RecordSummary[]>(`/matter-records${query({ state, page, perPage })}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}
export const getMatterRecord = async (matterId: number) =>
  (await api.get<MatterRecord>(`/matter-records/${matterId}`)).data
export const placeHold = async (matterId: number, reason: string) =>
  (await api.post<LegalHold>('/legal-holds', { matterId, reason })).data
export const releaseHold = async (id: number, reason: string, version: number) =>
  (await api.post<LegalHold>(`/legal-holds/${id}/release`, { reason, version })).data

const RECORD_BADGES: Record<RecordState, { label: string; severity: string }> = {
  held: { label: 'Legal hold', severity: 'danger' },
  ended: { label: 'Period ended', severity: 'warn' },
  keeping: { label: 'Keeping', severity: 'success' },
  permanent: { label: 'Permanent', severity: 'success' },
  no_period: { label: 'No period set', severity: 'secondary' },
  open: { label: 'Not closed', severity: 'secondary' },
}
export const recordBadge = (state: RecordState) => RECORD_BADGES[state]

/** Where a file stands, in a sentence. A hold never hides the period behind it. */
export function keepingText(
  record: Pick<RecordSummary, 'state' | 'closedOn' | 'years' | 'keepUntil' | 'source'>,
): string {
  const period = !record.closedOn
    ? 'The period starts when the matter closes.'
    : record.keepUntil
      ? `Kept until ${record.keepUntil}.`
      : record.source
        ? 'Kept permanently.'
        : 'No retention period covers this file.'
  if (record.state === 'held') return `Its records must be kept while the hold lasts. ${period}`
  if (record.state === 'ended')
    return `The period ended on ${record.keepUntil}. Nothing is removed automatically.`
  return period
}

// ---- helpers ------------------------------------------------------------------------

const LABELS: Record<string, string> = {
  on_hold: 'On hold',
  other_party_solicitor: "Other party's solicitor",
  yes_no: 'Yes / no',
}

/** "other_party" -> "Other party". */
export const labelOf = (value: string) =>
  LABELS[value] ?? (value ? value.charAt(0).toUpperCase() + value.slice(1).replace(/_/g, ' ') : '')

export const severityOfStatus: Record<MatterStatus, string> = {
  open: 'success',
  on_hold: 'warn',
  closed: 'secondary',
}

/** "M00012 Smith purchase". */
export const headlineOf = (m: Pick<MatterHeadline, 'matterNumber' | 'title'>) =>
  `${m.matterNumber} ${m.title}`.trim()

/** The choices of a field, whether the API sent JSON text or a list. */
export function choicesOf(field: Pick<CustomField, 'choices'>): string[] {
  if (Array.isArray(field.choices)) return field.choices
  if (!field.choices) return []
  try {
    const parsed: unknown = JSON.parse(field.choices)
    return Array.isArray(parsed) ? parsed.map(String) : []
  } catch {
    return []
  }
}

/** "a, b,, c " -> ["a", "b", "c"]. */
export const splitChoices = (typed: string) =>
  typed
    .split(/[,\n]/)
    .map((c) => c.trim())
    .filter(Boolean)

/** A custom value as shown: yes/no as words, empty as a dash. */
export function displayValue(field: Pick<CustomFieldValue, 'fieldType' | 'value'>): string {
  if (field.value === '') return '—'
  if (field.fieldType === 'yes_no') return field.value === 'yes' ? 'Yes' : 'No'
  return field.value
}

/** By date, with those that have none last. Dates are `yyyy-mm-dd`, perhaps with a time. */
export const soonestFirst = <T extends { due: string }>(rows: T[]): T[] =>
  [...rows].sort((a, b) => (a.due || '9999').localeCompare(b.due || '9999'))

/** Stages that may be chosen for a matter of this type, in order. */
export function stagesFor(stages: Stage[], matterTypeId: number | ''): Stage[] {
  return stages
    .filter((s) => s.isActive && (s.matterTypeId === '' || s.matterTypeId === matterTypeId))
    .sort((a, b) => a.sortOrder - b.sortOrder || a.name.localeCompare(b.name))
}

/** A field key made from a label: "Settlement date" -> "settlement_date". */
export const keyFromLabel = (label: string) =>
  label
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^[^a-z]+|_+$/g, '')
    .slice(0, 50)
