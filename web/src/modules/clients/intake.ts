import { api } from '@/api/client'
import type { PageMeta } from '@/api/types'
import type { ContactKind } from './api'

/**
 * Enquiries, conflict checks, consultations, identity verifications and
 * authorities to instruct. Kept apart from api.ts, which holds contacts and
 * clients.
 */

// ---- enquiries ------------------------------------------------------------------

export type EnquiryStatus = 'open' | 'accepted' | 'declined' | 'withdrawn' | 'converted'
export type PartyRole = 'prospective_client' | 'other_party' | 'related_party'

export const SOURCES = ['phone', 'email', 'web', 'walk_in', 'referral', 'other'] as const
export const PARTY_ROLES: PartyRole[] = ['prospective_client', 'other_party', 'related_party']

export interface Party {
  id?: number
  role: PartyRole
  kind: ContactKind
  givenNames: string
  familyName: string
  organisationName: string
  /** yyyy-mm-dd, or empty. */
  dateOfBirth: string
  email: string
  phone: string
  abn: string
  /** An existing contact this party is, or empty. */
  contactId: number | ''
  /** Set once the enquiry is converted. */
  clientId?: number | ''
  label?: string
}

export interface ConflictMatch {
  id: number
  partyLabel: string
  partyRole: PartyRole
  reason: string
  matchedName: string
  detail: string
  contactId: number | ''
  clientNumber: string
  clientStatus: string
  enquiryId: number | ''
}

export interface ConflictDecision {
  id: number
  outcome: DecisionOutcome
  reasons: string
  decidedBy: string
  decidedAt: string
}

export interface ConflictConsent {
  id: number
  givenBy: string
  givenOn: string
  method: string
  reference: string
  notes: string
  recordedBy: string
}

export type DecisionOutcome = 'no_conflict' | 'act_with_consent' | 'cannot_act'
export const OUTCOMES: DecisionOutcome[] = ['no_conflict', 'act_with_consent', 'cannot_act']
export const CONSENT_METHODS = ['written', 'email', 'signed_form', 'other'] as const

export interface ConflictCheck {
  id: number
  enquiryId: number
  status: 'awaiting_decision' | 'decided' | 'superseded'
  matchCount: number
  runBy: string
  runAt: string
  version: number
  matches: ConflictMatch[]
  /** Newest first: the first is the one that counts. */
  decisions: ConflictDecision[]
  consents: ConflictConsent[]
}

export interface Clearance {
  cleared: boolean
  reason: string
  checkId: number | ''
  outcome: DecisionOutcome | ''
}

export interface Consultation {
  id: number
  enquiryId: number
  heldAt: string
  durationMinutes: number | ''
  staffId: number | ''
  notes: string
  version: number
}

export interface EnquirySummary {
  id: number
  receivedAt: string
  source: string
  summary: string
  status: EnquiryStatus
  urgentDate: string
  urgentNote: string
  outcomeReason: string
  version: number
  parties: Party[]
}

export interface Enquiry extends EnquirySummary {
  practiceAreaId: number | ''
  matterTypeId: number | ''
  assignedStaffId: number | ''
  convertedAt: string
  consultations: Consultation[]
  /** Newest first. */
  conflictChecks: ConflictCheck[]
  clearance: Clearance
}

export interface EnquiryInput {
  receivedAt?: string
  source?: string
  summary?: string
  practiceAreaId?: number | ''
  matterTypeId?: number | ''
  assignedStaffId?: number | ''
  urgentDate?: string
  urgentNote?: string
  parties?: Party[]
  version?: number
}

function query(params: Record<string, string | number | undefined>): string {
  const parts = Object.entries(params)
    .filter(([, value]) => value !== undefined && value !== '')
    .map(([key, value]) => `${key}=${encodeURIComponent(String(value))}`)
  return parts.length ? `?${parts.join('&')}` : ''
}

export async function listEnquiries(
  filters: { q?: string; status?: string },
  page = 1,
  perPage = 25,
): Promise<{ items: EnquirySummary[]; meta: PageMeta }> {
  const res = await api.get<EnquirySummary[]>(`/enquiries${query({ ...filters, page, perPage })}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}
export const getEnquiry = async (id: number) => (await api.get<Enquiry>(`/enquiries/${id}`)).data
export const createEnquiry = async (input: EnquiryInput) =>
  (await api.post<Enquiry>('/enquiries', input)).data
export const updateEnquiry = async (id: number, input: EnquiryInput) =>
  (await api.patch<Enquiry>(`/enquiries/${id}`, input)).data

export type EnquiryAction = 'accept' | 'decline' | 'withdraw' | 'convert'
export const actOnEnquiry = async (
  id: number,
  action: EnquiryAction,
  body: { version?: number; outcomeReason?: string } = {},
) => (await api.post<Enquiry>(`/enquiries/${id}/${action}`, body)).data

/** Say a prospective client is a contact the check found; no contact undoes it. */
export const linkParty = async (
  enquiryId: number,
  input: { partyId: number; contactId: number | null; version: number },
) =>
  (
    await api.post<Enquiry>(`/enquiries/${enquiryId}/link`, {
      ...input,
      contactId: input.contactId ?? 0,
    })
  ).data

export const runConflictCheck = async (enquiryId: number) =>
  (await api.post<ConflictCheck>(`/enquiries/${enquiryId}/check`, {})).data
export const decideConflictCheck = async (
  checkId: number,
  input: { outcome: DecisionOutcome; reasons: string },
) => (await api.post<ConflictCheck>(`/conflict-checks/${checkId}/decide`, input)).data
export const recordConsent = async (
  checkId: number,
  input: {
    givenBy: string
    givenOn: string
    consentMethod: string
    reference?: string
    notes?: string
  },
) => (await api.post<ConflictCheck>(`/conflict-checks/${checkId}/consent`, input)).data

export const addConsultation = async (input: {
  enquiryId: number
  heldAt: string
  durationMinutes?: number | ''
  notes?: string
}) => (await api.post<Consultation>('/consultations', input)).data
export const deleteConsultation = async (id: number) => {
  await api.delete<null>(`/consultations/${id}`)
}

// ---- reading an enquiry -------------------------------------------------------------

/** "walk_in" -> "Walk in". */
export const labelOf = (value: string) =>
  value ? value.replace(/_/g, ' ').replace(/^./, (c) => c.toUpperCase()) : ''

const REASONS: Record<string, string> = {
  name: 'Same name',
  former_name: 'Former name',
  alias: 'Also known as',
  similar_name: 'Similar name',
  email: 'Same email',
  phone: 'Same phone',
  abn: 'Same ABN',
  related: 'Related to a match',
  enquiry_party: 'In another enquiry',
}
export const labelOfReason = (reason: string) => REASONS[reason] ?? labelOf(reason)

export const blankParty = (role: PartyRole = 'prospective_client'): Party => ({
  role,
  kind: 'individual',
  givenNames: '',
  familyName: '',
  organisationName: '',
  dateOfBirth: '',
  email: '',
  phone: '',
  abn: '',
  contactId: '',
})

/** How a party reads in a list. */
export function nameOfParty(party: Party): string {
  return party.kind === 'organisation'
    ? party.organisationName
    : `${party.givenNames} ${party.familyName}`.trim()
}

/** The enquiry's current check (the newest not superseded), if any. */
export function currentCheck(enquiry: Pick<Enquiry, 'conflictChecks'>): ConflictCheck | null {
  return enquiry.conflictChecks.find((c) => c.status !== 'superseded') ?? null
}

/** Matches grouped by the party they were found for, in the order found. */
export function matchesByParty(
  check: ConflictCheck,
): { party: string; matches: ConflictMatch[] }[] {
  const groups: { party: string; matches: ConflictMatch[] }[] = []
  for (const match of check.matches) {
    let group = groups.find((g) => g.party === match.partyLabel)
    if (!group) {
      group = { party: match.partyLabel, matches: [] }
      groups.push(group)
    }
    group.matches.push(match)
  }
  return groups
}

/** Likenesses close enough to ask about before a new client is made. */
const STRONG_REASONS = ['name', 'former_name', 'alias', 'email', 'phone', 'abn']

const isLikeness = (match: ConflictMatch, party: Party) =>
  match.contactId !== '' &&
  match.reason !== 'related' &&
  match.partyRole === party.role &&
  match.partyLabel === nameOfParty(party)

/**
 * The prospective client a match can be linked to, or null. Two parties may
 * share a name: the one already linked to this contact comes first, then one
 * not linked to anybody.
 */
export function partyFor(parties: Party[], match: ConflictMatch): Party | null {
  const possible = parties.filter((p) => p.role === 'prospective_client' && isLikeness(match, p))
  return (
    possible.find((p) => p.contactId === match.contactId) ??
    possible.find((p) => !p.contactId) ??
    possible[0] ??
    null
  )
}

/** Prospective clients who look like somebody in the records and are not linked to them. */
export function mayBeClients(enquiry: Pick<Enquiry, 'parties' | 'conflictChecks'>): Party[] {
  const matches = currentCheck(enquiry)?.matches ?? []
  return enquiry.parties.filter(
    (p) =>
      p.role === 'prospective_client' &&
      !p.contactId &&
      matches.some((m) => STRONG_REASONS.includes(m.reason) && isLikeness(m, p)),
  )
}

/** The parties to save: one retyped as somebody else is no longer the linked contact. */
export function withCurrentLinks(parties: Party[], saved: Party[]): Party[] {
  const identity = (p: Party) =>
    [p.role, p.kind, nameOfParty(p), p.dateOfBirth, p.abn].join('|').toLowerCase()
  return parties.map((party) => {
    const before = saved.find((p) => p.id === party.id)
    return before && identity(before) !== identity(party) ? { ...party, contactId: '' } : party
  })
}

/**
 * What the enquiry is waiting for, in a sentence, so the page can say what
 * to do next.
 */
export function nextStep(
  enquiry: Pick<Enquiry, 'status' | 'conflictChecks' | 'clearance'>,
): string {
  switch (enquiry.status) {
    case 'converted':
      return 'Converted: the prospective clients are now clients.'
    case 'declined':
    case 'withdrawn':
      return `Closed (${enquiry.status}).`
    case 'accepted':
      return 'Accepted. Convert it to make the prospective clients clients.'
  }
  const check = currentCheck(enquiry)
  if (!check) return 'Run a conflict check on the parties.'
  if (!check.decisions.length) return 'Waiting for a lawyer to decide the conflict check.'
  if (enquiry.clearance.cleared) return 'Cleared. The enquiry can be accepted.'
  return enquiry.clearance.reason
}

// ---- identity ----------------------------------------------------------------------

export const VOI_METHODS = ['in_person', 'video', 'digital_id', 'identity_agent', 'other'] as const
export const VOI_OUTCOMES = ['verified', 'not_verified', 'referred'] as const
export const DOCUMENT_TYPES = [
  'passport',
  'drivers_licence',
  'birth_certificate',
  'citizenship_certificate',
  'medicare_card',
  'proof_of_age_card',
  'immicard',
  'company_search',
  'trust_deed',
  'other',
] as const
export const AUTHORITY_TYPES = [
  'director',
  'secretary',
  'authorised_officer',
  'attorney',
  'trustee',
  'partner',
  'other',
] as const

export interface VerificationDocument {
  documentType: string
  issuer: string
  /** Never more than the last four characters. */
  numberLast4: string
  expiresOn: string
}

export interface Verification {
  id: number
  contactId: number
  verifiedOn: string
  method: string
  standard: string
  outcome: string
  provider: string
  verifiedBy: string
  reviewOn: string
  notes: string
  recordedAt: string
  documents: VerificationDocument[]
}

/** `verificationMethod`, not `method`: that name is taken by the HTTP method on the server. */
export interface VerificationInput {
  contactId: number
  verifiedOn: string
  verificationMethod: string
  outcome: string
  standard?: string
  provider?: string
  reviewOn?: string
  notes?: string
  documents?: VerificationDocument[]
}

export interface Authority {
  id: number
  organisationContactId: number
  organisationName: string
  personContactId: number
  personName: string
  authorityType: string
  evidence: string
  validFrom: string
  validTo: string
}

export interface AuthorityInput {
  organisationContactId: number
  personContactId: number
  authorityType: string
  evidence?: string
  validFrom?: string
  validTo?: string
}

export const listVerifications = async (contactId: number) =>
  (await api.get<Verification[]>(`/contact-verifications?contactId=${contactId}`)).data
export const createVerification = async (input: VerificationInput) =>
  (await api.post<Verification>('/contact-verifications', input)).data

export const listAuthorities = async (contactId: number) =>
  (await api.get<Authority[]>(`/contact-authorities?contactId=${contactId}`)).data
export const createAuthority = async (input: AuthorityInput) =>
  (await api.post<Authority>('/contact-authorities', input)).data
export const deleteAuthority = async (id: number) => {
  await api.delete<null>(`/contact-authorities/${id}`)
}

/**
 * The last four characters of a document number, whatever was typed. The
 * screen keeps only these, so a full number never leaves the browser.
 */
export function lastFour(typed: string): string {
  return typed.replace(/[\s-]/g, '').slice(-4)
}
