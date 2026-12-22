import { api, apiRequest, saveDownload } from '@/api/client'
import type { Generated, GenerateFormInput } from '@/modules/documents/api'
import type { PageMeta } from '@/api/types'
import type { Money } from '@/modules/billing/api'

/**
 * Wills, the safe custody register, probate and the administration of
 * estates. An estate is read whole, with everything on it; each part is
 * changed on its own and the estate read again.
 *
 * Amounts travel as strings with two decimals and the server does all the
 * arithmetic. Anything that moves money in the estate account sends an
 * Idempotency-Key, so a double click or a retry posts once.
 */

export interface Page<T> {
  items: T[]
  meta: PageMeta
}

export interface Filters {
  q?: string
  status?: string
  matterId?: number
}

function query(params: Record<string, string | number | undefined>): string {
  const parts = Object.entries(params)
    .filter(([, value]) => value !== undefined && value !== '')
    .map(([key, value]) => `${key}=${encodeURIComponent(String(value))}`)
  return parts.length ? `?${parts.join('&')}` : ''
}

async function list<T>(
  path: string,
  filters: Filters,
  page: number,
  perPage: number,
): Promise<Page<T>> {
  const res = await api.get<T[]>(`/${path}${query({ ...filters, page, perPage })}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}

// ---- wills ---------------------------------------------------------------------------

export type WillStatus = 'draft' | 'approved' | 'signed' | 'retired'
export const WILL_STATUSES: WillStatus[] = ['draft', 'approved', 'signed', 'retired']
export const APPOINTMENT_ROLES = [
  'executor',
  'substitute_executor',
  'trustee',
  'guardian',
  'substitute_guardian',
  'other',
] as const
export const GIFT_KINDS = ['money', 'property', 'item', 'other'] as const

/** An id of '' or 0 means a typed name with no contact behind it. */
export interface Appointment {
  role: string
  contactId: number | ''
  personName: string
  note: string
}
export interface Gift {
  kind: string
  description: string
  amount: Money
  contactId: number | ''
  recipientName: string
  conditionText: string
  ifFails: string
}
export interface ResidueShare {
  contactId: number | ''
  recipientName: string
  shareNumerator: number | null
  shareDenominator: number | null
  conditionText: string
  ifFails: string
}
/** What approval has to settle. A blocking one must be fixed; another needs the approver's note. */
export interface WillIssue {
  key: string
  message: string
  blocking: boolean
}

export interface WillSummary {
  id: number
  matterId: number
  matterNumber: string
  matterTitle: string
  clientId: number
  testatorName: string
  kind: 'will' | 'codicil'
  status: WillStatus
  signedOn: string
  version: number
}

export interface Will extends WillSummary {
  background: string
  funeralWishes: string
  otherWishes: string
  approvedByName: string
  approvalNote: string
  signedAtPlace: string
  witnessNames: string
  signingNote: string
  retiredOn: string
  retiredReason: string
  createdByName: string
  appointments: Appointment[]
  gifts: Gift[]
  residue: ResidueShare[]
  issues: WillIssue[]
  /** The exact signed copy, once linked; {} until then. */
  signedDocument:
    { documentId: number; versionNumber: number; title: string } | Record<string, never>
}

export type WillCommand = 'approve' | 'redraft' | 'sign' | 'retire'

export const listWills = (filters: Filters, page = 1, perPage = 25) =>
  list<WillSummary>('wills', filters, page, perPage)
export const getWill = async (id: number) => (await api.get<Will>(`/wills/${id}`)).data
export const createWill = async (input: { matterId: number; clientId: number; kind: string }) =>
  (await api.post<Will>('/wills', input)).data
export const updateWill = async (id: number, input: Partial<Will> & { version: number }) =>
  (await api.patch<Will>(`/wills/${id}`, input)).data
export const generateWill = async (
  id: number,
  templateId: number,
  input: GenerateFormInput & { version: number },
) => (await api.post<Generated>(`/wills/${id}/generate`, { ...input, templateId })).data
export const commandWill = async (id: number, command: WillCommand, input: object) =>
  (await api.post<Will>(`/wills/${id}/${command}`, input)).data

const gcd = (a: number, b: number): number => (b === 0 ? a : gcd(b, a % b))

/**
 * What the shares add up to, exactly: "1" when they are the whole, "99/100"
 * when not, and '' while one is not filled in. The server checks it again.
 */
export function residueTotal(
  shares: Pick<ResidueShare, 'shareNumerator' | 'shareDenominator'>[],
): string {
  let top = 0
  let bottom = 1
  for (const { shareNumerator: n, shareDenominator: d } of shares) {
    if (!n || !d) return ''
    top = top * d + n * bottom
    bottom *= d
    const shared = gcd(top, bottom)
    top /= shared
    bottom /= shared
  }
  return bottom === 1 ? String(top) : `${top}/${bottom}`
}

// ---- safe custody --------------------------------------------------------------------

export const CUSTODY_KINDS = [
  'will',
  'codicil',
  'power_of_attorney',
  'deed',
  'grant',
  'other',
] as const

export interface CustodyRecord {
  id: number
  matterId: number
  matterNumber: string
  matterTitle: string
  willId: number | ''
  kind: string
  description: string
  ownerName: string
  packetReference: string
  location: string
  receivedOn: string
  receivedFrom: string
  status: 'held' | 'released'
  releasedOn: string
  releasedTo: string
  releaseAuthority: string
  releasedByName: string
  version: number
}

export const listCustody = (filters: Filters, page = 1, perPage = 25) =>
  list<CustodyRecord>('custody-records', filters, page, perPage)

// ---- estates -------------------------------------------------------------------------

export const WILL_BASES = ['will', 'no_will', 'unknown'] as const
export const GRANT_KINDS = [
  'probate',
  'administration',
  'administration_with_will',
  'reseal',
  'other',
] as const
export const ASSET_KINDS = [
  'real_property',
  'bank_account',
  'shares',
  'superannuation',
  'insurance',
  'vehicle',
  'personal',
  'business',
  'other',
] as const
export const VALUE_BASES = ['date_of_death', 'current', 'estimate'] as const
export const DEBT_STATUSES = ['claimed', 'accepted', 'rejected'] as const
export const ENTITLEMENT_BASES = ['will', 'intestacy', 'court_order', 'agreement', 'other'] as const

export interface EstateMatter {
  id: number
  matterNumber: string
  title: string
  status: string
}
export interface EstateSummary {
  id: number
  contactId: number | ''
  deceasedName: string
  dateOfDeath: string
  lastAddress: string
  willBasis: string
  willDated: string
  willId: number | ''
  note: string
  matters: EstateMatter[]
  version: number
}
export interface Requisition {
  id: number
  raisedOn: string
  respondBy: string
  details: string
  answeredOn: string
  answer: string
  /** The legal deadline for respondBy, once one is added. */
  deadlineId: number | ''
  version: number
}
export interface ProbateApplication {
  id: number
  grantKind: string
  applicantNames: string
  courtName: string
  courtReference: string
  noticePublishedOn: string
  noticeReference: string
  note: string
  status: 'preparing' | 'lodged' | 'granted' | 'refused' | 'withdrawn'
  lodgedOn: string
  decidedOn: string
  outcomeNote: string
  requisitions: Requisition[]
  version: number
}
export interface ProbateGrant {
  id: number
  applicationId: number | ''
  grantKind: string
  grantedOn: string
  grantedTo: string
  courtName: string
  grantReference: string
  note: string
  version: number
}
export interface EstateAsset {
  id: number
  kind: string
  description: string
  reference: string
  inEstate: boolean
  ownershipNote: string
  /** The newest valuation, or '' when there is none. */
  value: Money
  status: 'held' | 'realised' | 'transferred'
  /** What it was sold for, or handed over at. */
  outcome: Money
  valuations: { id: number; valuedOn: string; amount: Money; basis: string; source: string }[]
  version: number
}
export interface Debt {
  id: number
  creditorName: string
  description: string
  amount: Money
  status: 'claimed' | 'accepted' | 'rejected'
  note: string
  paid: Money
  outstanding: Money
  version: number
}
export interface Entitlement {
  id: number
  contactId: number | ''
  beneficiaryName: string
  entitlement: string
  basis: string
  sourceNote: string
  verifiedAt: string
  verifiedByName: string
  version: number
}
export interface PlanLine {
  id: number
  entitlementId: number
  beneficiaryName: string
  amount: Money
  paid: Money
  remaining: Money
}
export interface DistributionPlan {
  id: number
  planNumber: number
  title: string
  reserveAmount: Money
  reserveReason: string
  status: 'draft' | 'approved' | 'superseded' | 'discarded'
  approvedOn: string
  approvedByName: string
  approvalNote: string
  total: Money
  lines: PlanLine[]
  version: number
}
export type JournalKind =
  'realisation' | 'income' | 'expense' | 'liability_payment' | 'distribution' | 'transfer_in_kind'
export interface Journal {
  id: number
  journalNumber: number
  kind: JournalKind
  journalDate: string
  amount: Money
  counterpartyName: string
  description: string
  reference: string
  reversesId: number | ''
  status: 'posted' | 'reversed'
  postedByName: string
  version: number
}
export interface Estate extends EstateSummary {
  applications: ProbateApplication[]
  grants: ProbateGrant[]
  assets: EstateAsset[]
  liabilities: Debt[]
  entitlements: Entitlement[]
  plans: DistributionPlan[]
  journals: Journal[]
  summary: {
    cash: Money
    assets: Money
    income: Money
    expenses: Money
    debtsPaid: Money
    distributions: Money
    debtsOwed: Money
    reserve: Money
    available: Money
  }
}

export const JOURNAL_LABELS: Record<JournalKind, string> = {
  realisation: 'Asset sold or collected',
  income: 'Income received',
  expense: 'Expense paid',
  liability_payment: 'Debt paid',
  distribution: 'Paid to a beneficiary',
  transfer_in_kind: 'Asset handed over',
}

/** A journal's effect on cash, signed: '' when it moved none. */
export function cashEffect(journal: Pick<Journal, 'kind' | 'amount' | 'reversesId'>): Money {
  if (journal.kind === 'transfer_in_kind') return ''
  const isIn = journal.kind === 'realisation' || journal.kind === 'income'
  return isIn === (journal.reversesId === '') ? journal.amount : `-${journal.amount}`
}

export const listEstates = (filters: Filters, page = 1, perPage = 25) =>
  list<EstateSummary>('estates', filters, page, perPage)
export const getEstate = async (id: number) => (await api.get<Estate>(`/estates/${id}`)).data
/** The account as a PDF: with a beneficiary, their copy, which names no other. */
export const downloadAccount = (id: number, entitlementId: number | null) =>
  saveDownload(
    `/estate-account-pdfs/${id}${entitlementId ? `?entitlementId=${entitlementId}` : ''}`,
  )

// ---- changing any of it --------------------------------------------------------------

/** The resources that are written one record at a time. */
export type Part =
  | 'custody-records'
  | 'estates'
  | 'probate-applications'
  | 'probate-requisitions'
  | 'probate-grants'
  | 'estate-assets'
  | 'estate-liabilities'
  | 'estate-entitlements'
  | 'estate-distribution-plans'

export const createPart = async <T = unknown>(part: Part, input: object) =>
  (await api.post<T>(`/${part}`, input)).data
export const updatePart = async (part: Part, id: number, input: object) =>
  (await api.patch<unknown>(`/${part}/${id}`, input)).data
export const commandPart = async (part: Part, id: number, command: string, input: object) =>
  (await api.post<unknown>(`/${part}/${id}/${command}`, input)).data
export const removePart = async (part: Part, id: number) => {
  await api.delete<null>(`/${part}/${id}`)
}

/** Post to the estate account once: the same key again answers with the first result. */
async function postOnce(path: string, input: object, key: string): Promise<Journal> {
  const res = await apiRequest<Journal>(path, {
    method: 'POST',
    headers: { 'Idempotency-Key': key },
    body: JSON.stringify(input),
  })
  return res.data
}
export const postJournal = (input: object, key: string) => postOnce('/estate-journals', input, key)
export const reverseJournal = (id: number, input: object, key: string) =>
  postOnce(`/estate-journals/${id}/reverse`, input, key)
export const transferAsset = (assetId: number, input: object, key: string) =>
  postOnce(`/estate-assets/${assetId}/transfer`, input, key)
