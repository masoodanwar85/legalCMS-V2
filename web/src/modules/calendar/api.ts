import { api } from '@/api/client'
import type { PageMeta } from '@/api/types'

/**
 * Calendar events, legal deadlines and court proceedings.
 *
 * A legal date is a local day, an optional HH:MM time and the IANA time zone
 * it was set in. It is shown exactly as set, never converted to the viewer's
 * zone. Nothing here calculates a deadline: a person enters the date and its
 * source, and a second person verifies it.
 */

// ---- shared ------------------------------------------------------------------------

export const TIME_ZONES = [
  'Australia/Sydney',
  'Australia/Melbourne',
  'Australia/Brisbane',
  'Australia/Adelaide',
  'Australia/Darwin',
  'Australia/Perth',
  'Australia/Hobart',
  'Australia/Lord_Howe',
  'Australia/Eucla',
  'Australia/Broken_Hill',
] as const
export const DEFAULT_ZONE = 'Australia/Sydney'

export type DueState = 'overdue' | 'today' | 'reminder' | 'upcoming' | 'finished' | 'none'

function query(params: Record<string, string | number | boolean | undefined>): string {
  const parts = Object.entries(params)
    .filter(([, value]) => value !== undefined && value !== '' && value !== false)
    .map(([key, value]) => `${key}=${encodeURIComponent(String(value))}`)
  return parts.length ? `?${parts.join('&')}` : ''
}

// ---- calendar feed and events ------------------------------------------------------

export type CalendarItemType = 'event' | 'deadline' | 'hearing'
export type EventKind = 'appointment' | 'meeting' | 'conference' | 'other'
export const EVENT_KINDS: EventKind[] = ['appointment', 'meeting', 'conference', 'other']

export interface CalendarItem {
  type: CalendarItemType
  id: number
  title: string
  kind: string
  date: string
  time: string
  endDate: string
  endTime: string
  timezone: string
  location: string
  /** Deadlines: open, met or unverified. Hearings: listed, adjourned, vacated, heard. */
  status: string
  matterId: number | ''
  matterNumber: string
  proceedingId: number | ''
  detail: string
}

export interface CalendarFilters {
  from?: string
  to?: string
  matterId?: number
  mine?: boolean
  /** Nobody active is on it, and it falls to the user to put someone on it. */
  unassigned?: boolean
  /** Comma-separated: event, deadline, hearing. */
  kinds?: string
}

export const listCalendar = async (filters: CalendarFilters) =>
  (await api.get<CalendarItem[]>(`/calendar${query({ ...filters })}`)).data

export interface CalendarEvent {
  id: number
  matterId: number | ''
  staffId: number | ''
  kind: EventKind
  title: string
  description: string
  location: string
  startsOn: string
  startsTime: string
  endsOn: string
  endsTime: string
  timezone: string
  version: number
}

export type EventInput = Partial<Omit<CalendarEvent, 'id' | 'matterId' | 'staffId'>> & {
  matterId?: number
  staffId?: number
}

export const getEvent = async (id: number) =>
  (await api.get<CalendarEvent>(`/calendar-events/${id}`)).data
export const createEvent = async (input: EventInput) =>
  (await api.post<CalendarEvent>('/calendar-events', input)).data
export const updateEvent = async (id: number, input: EventInput) =>
  (await api.patch<CalendarEvent>(`/calendar-events/${id}`, input)).data
export const deleteEvent = async (id: number) => {
  await api.delete<null>(`/calendar-events/${id}`)
}

// ---- deadlines ---------------------------------------------------------------------

export type DeadlineKind = 'court' | 'statutory' | 'limitation' | 'contractual' | 'other'
export type SourceType =
  'court_order' | 'court_rules' | 'legislation' | 'contract' | 'correspondence' | 'other'
export type DeadlineStatus = 'open' | 'met' | 'vacated'
export type DeadlineAction = 'verify' | 'complete'

export const DEADLINE_KINDS: DeadlineKind[] = [
  'court',
  'statutory',
  'limitation',
  'contractual',
  'other',
]
export const SOURCE_TYPES: SourceType[] = [
  'court_order',
  'court_rules',
  'legislation',
  'contract',
  'correspondence',
  'other',
]

export interface DeadlineRevision {
  id: number
  previousDueOn: string
  previousDueTime: string
  /** Set when the zone changed. */
  previousTimezone: string
  /** Set when the source changed. */
  previousSource: string
  newDueOn: string
  newDueTime: string
  timezone: string
  reason: string
  sourceReference: string
  changedBy: string
  changedAt: string
}

export interface Deadline {
  id: number
  matterId: number
  matterNumber?: string
  matterTitle?: string
  proceedingId: number | ''
  proceedingTitle?: string
  kind: DeadlineKind
  title: string
  description: string
  dueOn: string
  dueTime: string
  timezone: string
  originalDueOn: string
  sourceType: SourceType
  sourceReference: string
  remindDaysBefore: number | ''
  responsibleStaffId: number | ''
  responsibleName: string
  status: DeadlineStatus
  dateSetByUserId: number | ''
  verifiedByUserId: number | ''
  verifiedBy: string
  verifiedAt: string
  verified: boolean
  completedAt: string
  completedBy: string
  /** Why it was vacated. */
  closedReason: string
  dueState: DueState
  version: number
  /** On GET /deadlines/:id only. */
  revisions?: DeadlineRevision[]
}

export interface DeadlineInput {
  matterId?: number
  proceedingId?: number
  kind?: DeadlineKind
  title?: string
  description?: string
  dueOn?: string
  dueTime?: string
  timezone?: string
  sourceType?: SourceType
  sourceReference?: string
  remindDaysBefore?: number | ''
  responsibleStaffId?: number
  /** Why the source changed, kept in the history. */
  reason?: string
  version?: number
}

export interface DeadlineFilters {
  matterId?: number
  proceedingId?: number
  mine?: boolean
  /** Nobody active is on it, and it falls to the user to put someone on it. */
  unassigned?: boolean
  unverified?: boolean
  /** open (default), met, vacated, all */
  status?: string
  due?: '' | 'overdue' | 'week' | 'month' | 'reminders'
  from?: string
  to?: string
}

export async function listDeadlines(
  filters: DeadlineFilters,
  page = 1,
  perPage = 25,
): Promise<{ items: Deadline[]; meta: PageMeta }> {
  const res = await api.get<Deadline[]>(`/deadlines${query({ ...filters, page, perPage })}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}
export const getDeadline = async (id: number) => (await api.get<Deadline>(`/deadlines/${id}`)).data
export const createDeadline = async (input: DeadlineInput) =>
  (await api.post<Deadline>('/deadlines', input)).data
/**
 * Title, description, kind, source, reminder and responsibility. Not the date.
 * A new source clears verification and is kept in the history with `reason`.
 */
export const updateDeadline = async (id: number, input: DeadlineInput) =>
  (await api.patch<Deadline>(`/deadlines/${id}`, input)).data
export const rescheduleDeadline = async (
  id: number,
  input: {
    dueOn: string
    dueTime?: string
    timezone?: string
    reason: string
    sourceReference?: string
  },
  version: number,
) => (await api.post<Deadline>(`/deadlines/${id}/reschedule`, { ...input, version })).data
export const actOnDeadline = async (id: number, action: DeadlineAction, version: number) =>
  (await api.post<Deadline>(`/deadlines/${id}/${action}`, { version })).data
export const vacateDeadline = async (id: number, reason: string, version: number) =>
  (await api.post<Deadline>(`/deadlines/${id}/vacate`, { reason, version })).data
export const reopenDeadline = async (id: number, reason: string, version: number) =>
  (await api.post<Deadline>(`/deadlines/${id}/reopen`, { reason, version })).data

// ---- proceedings -------------------------------------------------------------------

export type ProceedingStatus = 'active' | 'stayed' | 'concluded' | 'discontinued'
export type PartyRole =
  | 'plaintiff'
  | 'defendant'
  | 'applicant'
  | 'respondent'
  | 'appellant'
  | 'cross_claimant'
  | 'cross_defendant'
  | 'third_party'
  | 'intervener'
  | 'interested_party'
  | 'other'
export type HearingKind =
  | 'directions'
  | 'mention'
  | 'callover'
  | 'interlocutory'
  | 'conference'
  | 'mediation'
  | 'pre_trial'
  | 'final_hearing'
  | 'judgment'
  | 'appeal'
  | 'other'
export type HearingStatus = 'listed' | 'adjourned' | 'vacated' | 'heard'
export type OrderKind = 'interlocutory' | 'consent' | 'final' | 'other'
export type ObligedParty = 'us' | 'other_side' | 'all_parties' | 'court' | 'other'
export type FiledBy = 'us' | 'other_side' | 'other'
export type FilingMethod = 'online' | 'registry' | 'post' | 'other'
export type FilingStatus = 'prepared' | 'lodged' | 'accepted' | 'rejected'
export type ServiceMethod =
  'personal' | 'post' | 'email' | 'online' | 'solicitor' | 'substituted' | 'other'

export const PROCEEDING_STATUSES: ProceedingStatus[] = [
  'active',
  'stayed',
  'concluded',
  'discontinued',
]
export const PARTY_ROLES: PartyRole[] = [
  'plaintiff',
  'defendant',
  'applicant',
  'respondent',
  'appellant',
  'cross_claimant',
  'cross_defendant',
  'third_party',
  'intervener',
  'interested_party',
  'other',
]
export const HEARING_KINDS: HearingKind[] = [
  'directions',
  'mention',
  'callover',
  'interlocutory',
  'conference',
  'mediation',
  'pre_trial',
  'final_hearing',
  'judgment',
  'appeal',
  'other',
]
export const ORDER_KINDS: OrderKind[] = ['interlocutory', 'consent', 'final', 'other']
export const OBLIGED_PARTIES: ObligedParty[] = ['us', 'other_side', 'all_parties', 'court', 'other']
export const FILED_BY: FiledBy[] = ['us', 'other_side', 'other']
export const FILING_METHODS: FilingMethod[] = ['online', 'registry', 'post', 'other']
export const FILING_STATUSES: FilingStatus[] = ['prepared', 'lodged', 'accepted', 'rejected']
export const SERVICE_METHODS: ServiceMethod[] = [
  'personal',
  'post',
  'email',
  'online',
  'solicitor',
  'substituted',
  'other',
]

export interface ProceedingMatter {
  id: number
  matterId: number
  matterNumber: string
  title: string
  note: string
}

export interface ProceedingParty {
  id: number
  proceedingId: number
  contactId: number
  name: string
  role: PartyRole
  representedById: number | ''
  representedBy: string
  isOurClient: boolean
  sortOrder: number
}

export interface Hearing {
  id: number
  proceedingId: number
  kind: HearingKind
  listedOn: string
  listedTime: string
  timezone: string
  location: string
  judicialOfficer: string
  appearingStaffId: number | ''
  appearingName?: string
  status: HearingStatus
  adjournedFromHearingId: number | ''
  /** The listing this one was adjourned to, if any. */
  adjournedToId?: number | ''
  adjournmentReason: string
  outcome: string
  version: number
}

export interface Obligation {
  id: number
  courtOrderId: number
  description: string
  pageReference: string
  obligedParty: ObligedParty
  dueOn: string
  dueTime: string
  timezone: string
  recordedByUserId: number | ''
  verifiedByUserId: number | ''
  verifiedBy: string
  verifiedAt: string
  deadlineId: number | ''
  sortOrder: number
  version: number
}

export interface CourtOrder {
  id: number
  proceedingId: number
  hearingId: number | ''
  madeOn: string
  judicialOfficer: string
  kind: OrderKind
  summary: string
  orderText: string
  sourceReference: string
  version: number
  obligations: Obligation[]
}

export interface Filing {
  id: number
  proceedingId: number
  documentTitle: string
  filedBy: FiledBy
  filingMethod: FilingMethod
  status: FilingStatus
  lodgedOn: string
  acceptedOn: string
  courtReference: string
  notes: string
  version: number
}

export interface Service {
  id: number
  proceedingId: number
  filingId: number | ''
  documentTitle: string
  servedOnId: number | ''
  servedOnName: string
  serviceMethod: ServiceMethod
  servedOn: string
  servedTime: string
  servedBy: string
  proofOfService: string
  notes: string
  version: number
}

export interface Proceeding {
  id: number
  title: string
  courtName: string
  registry: string
  division: string
  fileNumber: string
  jurisdictionId: number | ''
  status: ProceedingStatus
  commencedOn: string
  concludedOn: string
  notes: string
  version: number
  matters: ProceedingMatter[]
  /** On GET /proceedings?matterId= only. */
  nextHearing?: Hearing | Record<string, never>
  /** On GET /proceedings/:id only. */
  participants?: ProceedingParty[]
  hearings?: Hearing[]
  orders?: CourtOrder[]
  filings?: Filing[]
  services?: Service[]
  deadlines?: Deadline[]
}

export type ProceedingInput = Partial<
  Pick<
    Proceeding,
    | 'title'
    | 'courtName'
    | 'registry'
    | 'division'
    | 'fileNumber'
    | 'status'
    | 'commencedOn'
    | 'concludedOn'
    | 'notes'
    | 'version'
  >
> & { matterId?: number; jurisdictionId?: number }

export const listProceedings = async (matterId: number) =>
  (await api.get<Proceeding[]>(`/proceedings?matterId=${matterId}`)).data
export const getProceeding = async (id: number) =>
  (await api.get<Proceeding>(`/proceedings/${id}`)).data
export const createProceeding = async (input: ProceedingInput) =>
  (await api.post<Proceeding>('/proceedings', input)).data
export const updateProceeding = async (id: number, input: ProceedingInput) =>
  (await api.patch<Proceeding>(`/proceedings/${id}`, input)).data

export const linkMatter = async (proceedingId: number, matterId: number, note = '') =>
  (await api.post<Proceeding>('/matter-proceedings', { proceedingId, matterId, note })).data
export const unlinkMatter = async (id: number) => {
  await api.delete<null>(`/matter-proceedings/${id}`)
}

export const addParty = async (input: {
  proceedingId: number
  contactId: number
  role: PartyRole
  representedById?: number
  isOurClient?: boolean
}) => (await api.post<Proceeding>('/proceeding-participants', input)).data
export const removeParty = async (id: number) => {
  await api.delete<null>(`/proceeding-participants/${id}`)
}

export interface HearingInput {
  proceedingId?: number
  kind?: HearingKind
  listedOn?: string
  listedTime?: string
  timezone?: string
  location?: string
  judicialOfficer?: string
  appearingStaffId?: number
  status?: 'listed' | 'heard'
  outcome?: string
  version?: number
}

/** Who can be sent to a hearing. Whoever is already going stays in the list. */
export function appearingOptions(
  staff: { id: number; displayName: string }[],
  hearing?: Pick<Hearing, 'appearingStaffId' | 'appearingName'>,
): { label: string; value: number }[] {
  const choices = staff.map((s) => ({ label: s.displayName, value: s.id }))
  const going = hearing?.appearingStaffId
  if (going && !choices.some((c) => c.value === going)) {
    choices.push({ label: hearing.appearingName || 'Someone no longer listed', value: going })
  }
  return choices
}

export const createHearing = async (input: HearingInput) =>
  (await api.post<Hearing>('/hearings', input)).data
export const updateHearing = async (id: number, input: HearingInput) =>
  (await api.patch<Hearing>(`/hearings/${id}`, input)).data
/** Keeps this listing as adjourned and returns the new one. */
export const adjournHearing = async (
  id: number,
  input: { listedOn: string; listedTime?: string; timezone?: string; reason: string },
  version: number,
) => (await api.post<Hearing>(`/hearings/${id}/adjourn`, { ...input, version })).data
export const vacateHearing = async (id: number, reason: string, version: number) =>
  (await api.post<Hearing>(`/hearings/${id}/vacate`, { reason, version })).data

export interface OrderInput {
  proceedingId?: number
  hearingId?: number
  madeOn?: string
  judicialOfficer?: string
  kind?: OrderKind
  summary?: string
  orderText?: string
  sourceReference?: string
  version?: number
}

export const createOrder = async (input: OrderInput) =>
  (await api.post<CourtOrder>('/court-orders', input)).data
export const updateOrder = async (id: number, input: OrderInput) =>
  (await api.patch<CourtOrder>(`/court-orders/${id}`, input)).data
export const deleteOrder = async (id: number) => {
  await api.delete<null>(`/court-orders/${id}`)
}

export interface ObligationInput {
  courtOrderId?: number
  description?: string
  pageReference?: string
  obligedParty?: ObligedParty
  dueOn?: string
  dueTime?: string
  timezone?: string
  version?: number
}

export const createObligation = async (input: ObligationInput) =>
  (await api.post<Obligation>('/court-order-obligations', input)).data
export const updateObligation = async (id: number, input: ObligationInput) =>
  (await api.patch<Obligation>(`/court-order-obligations/${id}`, input)).data
export const deleteObligation = async (id: number) => {
  await api.delete<null>(`/court-order-obligations/${id}`)
}
export const verifyObligation = async (id: number, version: number) =>
  (await api.post<Obligation>(`/court-order-obligations/${id}/verify`, { version })).data
/** Turns a verified obligation into a deadline on the matter. */
export const scheduleObligation = async (id: number, version: number, matterId?: number) =>
  (
    await api.post<Obligation>(`/court-order-obligations/${id}/schedule`, {
      version,
      ...(matterId ? { matterId } : {}),
    })
  ).data

export type FilingInput = Partial<Omit<Filing, 'id'>>
export const createFiling = async (input: FilingInput) =>
  (await api.post<Filing>('/document-filings', input)).data
export const updateFiling = async (id: number, input: FilingInput) =>
  (await api.patch<Filing>(`/document-filings/${id}`, input)).data
export const deleteFiling = async (id: number) => {
  await api.delete<null>(`/document-filings/${id}`)
}

export type ServiceInput = Partial<Omit<Service, 'id' | 'servedOnId' | 'filingId'>> & {
  servedOnId?: number
  filingId?: number
}
export const createService = async (input: ServiceInput) =>
  (await api.post<Service>('/document-services', input)).data
export const updateService = async (id: number, input: ServiceInput) =>
  (await api.patch<Service>(`/document-services/${id}`, input)).data
export const deleteService = async (id: number) => {
  await api.delete<null>(`/document-services/${id}`)
}

// ---- helpers -----------------------------------------------------------------------

const LABELS: Record<string, string> = {
  court_order: 'Court order',
  court_rules: 'Court rules',
  cross_claimant: 'Cross-claimant',
  cross_defendant: 'Cross-defendant',
  pre_trial: 'Pre-trial',
  other_side: 'Other side',
  all_parties: 'All parties',
}

export const labelOf = (value: string) =>
  LABELS[value] ?? (value ? value.charAt(0).toUpperCase() + value.slice(1).replace(/_/g, ' ') : '')

/** "Sydney" from "Australia/Sydney", "Lord Howe" from "Australia/Lord_Howe". */
export const zoneLabel = (zone: string) => (zone.split('/').pop() ?? zone).replace(/_/g, ' ')

export const ZONE_OPTIONS = TIME_ZONES.map((zone) => ({ label: zoneLabel(zone), value: zone }))

/**
 * A legal date as set: "2027-03-01 16:00 (Perth)". The zone is named only
 * when it differs from `homeZone`, so a Sydney firm sees Perth dates flagged.
 */
export function whenOf(
  date: string,
  time: string,
  zone: string,
  homeZone: string = DEFAULT_ZONE,
): string {
  if (!date) return ''
  const parts = [date]
  if (time) parts.push(time)
  if (zone && zone !== homeZone) parts.push(`(${zoneLabel(zone)})`)
  return parts.join(' ')
}

/** What to show beside a deadline. Null for nothing. */
export function deadlineBadge(
  deadline: Pick<Deadline, 'dueState' | 'status'>,
): { label: string; severity: string } | null {
  if (deadline.status === 'met') return { label: 'Met', severity: 'success' }
  if (deadline.status === 'vacated') return { label: 'Vacated', severity: 'secondary' }
  switch (deadline.dueState) {
    case 'overdue':
      return { label: 'Overdue', severity: 'danger' }
    case 'today':
      return { label: 'Due today', severity: 'warn' }
    case 'reminder':
      return { label: 'Coming up', severity: 'info' }
    default:
      return null
  }
}

/**
 * Whether this user may verify the deadline: they hold deadlines.verify, it
 * is open and unverified, and they are not the person who set its date.
 */
export function canVerify(
  deadline: Pick<Deadline, 'status' | 'verified' | 'dateSetByUserId'>,
  userId: number,
  can: (permission: string) => boolean,
): boolean {
  return (
    can('deadlines.verify') &&
    deadline.status === 'open' &&
    !deadline.verified &&
    deadline.dateSetByUserId !== userId
  )
}

/** Same rule for a court order obligation: verified by someone other than its recorder. */
export function canVerifyObligation(
  obligation: Pick<Obligation, 'verifiedAt' | 'recordedByUserId' | 'deadlineId'>,
  userId: number,
  can: (permission: string) => boolean,
): boolean {
  return (
    can('deadlines.verify') &&
    !obligation.verifiedAt &&
    obligation.deadlineId === '' &&
    obligation.recordedByUserId !== userId
  )
}

/** Calendar items grouped by day, in the order the API sent them. */
export function byDay(items: CalendarItem[]): { date: string; items: CalendarItem[] }[] {
  const days: { date: string; items: CalendarItem[] }[] = []
  for (const item of items) {
    const last = days[days.length - 1]
    if (last && last.date === item.date) last.items.push(item)
    else days.push({ date: item.date, items: [item] })
  }
  return days
}

/** yyyy-mm-dd for a local Date, without converting through UTC. */
export function isoDay(day: Date): string {
  const pad = (n: number) => String(n).padStart(2, '0')
  return `${day.getFullYear()}-${pad(day.getMonth() + 1)}-${pad(day.getDate())}`
}

/** The day `days` after `from` (yyyy-mm-dd). */
export function addDays(from: string, days: number): string {
  const day = localDay(from)
  day.setDate(day.getDate() + days)
  return isoDay(day)
}

/** A yyyy-mm-dd day as a local Date at midnight. */
export function localDay(day: string): Date {
  const [y = 1970, m = 1, d = 1] = day.split('-').map(Number)
  return new Date(y, m - 1, d)
}

/**
 * Hearings in listing order, each with the chain of listings it came from.
 * An adjourned hearing points forward to its new date; nothing is lost.
 */
export function listingHistory(hearings: Hearing[], id: number): Hearing[] {
  const byId = new Map(hearings.map((h) => [h.id, h]))
  const chain: Hearing[] = []
  let current = byId.get(id)
  const seen = new Set<number>()
  while (current && !seen.has(current.id)) {
    seen.add(current.id)
    chain.unshift(current)
    current =
      current.adjournedFromHearingId === '' ? undefined : byId.get(current.adjournedFromHearingId)
  }
  return chain
}

export const severityOfHearing: Record<HearingStatus, string> = {
  listed: 'info',
  adjourned: 'warn',
  vacated: 'secondary',
  heard: 'success',
}

export const iconOfType: Record<CalendarItemType, string> = {
  event: 'pi pi-calendar',
  deadline: 'pi pi-flag',
  hearing: 'pi pi-building-columns',
}
