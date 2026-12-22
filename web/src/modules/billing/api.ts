import { api, apiRequest, saveDownload } from '@/api/client'
import type { PageMeta } from '@/api/types'

/**
 * Billing: rates, charging rules, estimates, disclosures and costs
 * agreements; time and disbursements; invoices, credit notes and payments.
 *
 * Amounts travel as strings with two decimals ("1234.50") and are only
 * formatted here, never added up: the server does the arithmetic exactly.
 * Issuing an invoice and recording a payment send an Idempotency-Key, so a
 * double click or a retry after a dropped connection does it once.
 */

// ---- shared ------------------------------------------------------------------------

/** An amount of money as the API sends it: "1234.50". */
export type Money = string

function query(params: Record<string, string | number | boolean | undefined>): string {
  const parts = Object.entries(params)
    .filter(([, value]) => value !== undefined && value !== '' && value !== false)
    .map(([key, value]) => `${key}=${encodeURIComponent(String(value))}`)
  return parts.length ? `?${parts.join('&')}` : ''
}

/** "1234.5" -> "$1,234.50"; "" -> "". */
export function formatMoney(amount: Money | number | null | undefined): string {
  if (amount === null || amount === undefined || amount === '') return ''
  const value = Number(amount)
  if (Number.isNaN(value)) return String(amount)
  return value.toLocaleString('en-AU', { style: 'currency', currency: 'AUD' })
}

/** 90 -> "1h 30m"; 6 -> "6m". */
export function formatMinutes(minutes: number | '' | null | undefined): string {
  if (minutes === '' || minutes === null || minutes === undefined) return ''
  const hours = Math.floor(minutes / 60)
  const rest = minutes % 60
  if (!hours) return `${rest}m`
  return rest ? `${hours}h ${rest}m` : `${hours}h`
}

/** snake_case as a label: "written_off" -> "Written off". */
export function labelOf(value: string): string {
  const spaced = value.replace(/_/g, ' ')
  return spaced.charAt(0).toUpperCase() + spaced.slice(1)
}

/** A key for one attempt at an action that must happen once. */
export function newIdempotencyKey(): string {
  return typeof crypto !== 'undefined' && 'randomUUID' in crypto
    ? crypto.randomUUID()
    : `${Date.now()}-${Math.random().toString(36).slice(2)}`
}

export type BillingState = 'unbilled' | 'reserved' | 'billed' | 'written_off' | 'not_billable'

/** How a charge's state looks as a tag. */
export function stateBadge(state: BillingState): { label: string; severity: string } {
  switch (state) {
    case 'billed':
      return { label: 'Billed', severity: 'success' }
    case 'reserved':
      return { label: 'On a draft', severity: 'info' }
    case 'written_off':
      return { label: 'Written off', severity: 'secondary' }
    case 'not_billable':
      return { label: 'Not billed', severity: 'secondary' }
    default:
      return { label: 'Unbilled', severity: 'warn' }
  }
}

// ---- rates and charging rules --------------------------------------------------------

export interface BillingRate {
  id: number
  staffId: number
  staffName: string
  effectiveFrom: string
  hourlyRate: Money
  note: string
  createdByName: string
}

export const listRates = async (staffId?: number) =>
  (await api.get<BillingRate[]>(`/billing-rates${query({ staffId })}`)).data
export const createRate = async (input: {
  staffId: number
  effectiveFrom: string
  hourlyRate: string
  note?: string
}) => (await api.post<BillingRate>('/billing-rates', input)).data

export type ChargeBasis = 'hourly' | 'fixed_fee'

export interface ChargingRule {
  id: number
  matterId: number
  effectiveFrom: string
  basis: ChargeBasis
  billingUnitMinutes: number
  hourlyRate: Money
  fixedFeeAmount: Money
  note: string
}

export const listRules = async (matterId: number) =>
  (await api.get<ChargingRule[]>(`/charging-rules${query({ matterId })}`)).data
export const createRule = async (input: {
  matterId: number
  effectiveFrom: string
  basis: ChargeBasis
  billingUnitMinutes?: number
  hourlyRate?: string
  fixedFeeAmount?: string
  note?: string
}) => (await api.post<ChargingRule>('/charging-rules', input)).data

// ---- estimates, disclosures, agreements ------------------------------------------------

export interface CostEstimate {
  id: number
  matterId: number
  versionNumber: number
  amountExGst: Money
  basis: string
  providedOn: string
  createdByName: string
}

export const listEstimates = async (matterId: number) =>
  (await api.get<CostEstimate[]>(`/cost-estimates${query({ matterId })}`)).data
export const createEstimate = async (input: {
  matterId: number
  amountExGst: string
  basis: string
  providedOn?: string
}) => (await api.post<CostEstimate>('/cost-estimates', input)).data

export type DisclosureMethod = 'letter' | 'email' | 'in_person' | 'other'
export const DISCLOSURE_METHODS: DisclosureMethod[] = ['letter', 'email', 'in_person', 'other']

export interface CostDisclosure {
  id: number
  matterId: number
  disclosedOn: string
  disclosureMethod: DisclosureMethod
  recipientName: string
  costEstimateId: number | ''
  documentId: number | ''
  summary: string
}

export const listDisclosures = async (matterId: number) =>
  (await api.get<CostDisclosure[]>(`/cost-disclosures${query({ matterId })}`)).data
export const createDisclosure = async (input: {
  matterId: number
  disclosedOn: string
  disclosureMethod: DisclosureMethod
  recipientName: string
  costEstimateId?: number
  summary?: string
}) => (await api.post<CostDisclosure>('/cost-disclosures', input)).data

export type AgreementStatus = 'draft' | 'signed' | 'superseded'

export interface CostAgreement {
  id: number
  matterId: number
  versionNumber: number
  title: string
  status: AgreementStatus
  documentId: number | ''
  termsSummary: string
  signedOn: string
  signedByName: string
  evidenceNote: string
  version: number
}

export const listAgreements = async (matterId: number) =>
  (await api.get<CostAgreement[]>(`/cost-agreements${query({ matterId })}`)).data
export const createAgreement = async (input: {
  matterId: number
  title: string
  termsSummary?: string
}) => (await api.post<CostAgreement>('/cost-agreements', input)).data
export const signAgreement = async (
  id: number,
  input: { signedOn: string; signedByName: string; evidenceNote?: string; version: number },
) => (await api.post<CostAgreement>(`/cost-agreements/${id}/sign`, input)).data

// ---- time ----------------------------------------------------------------------------

export interface TimeAdjustment {
  id: number
  amountChange: Money
  reason: string
  createdByName: string
  createdAt: string
}

export interface TimeEntry {
  id: number
  matterId: number
  matterNumber: string
  matterTitle: string
  staffId: number
  staffName: string
  workDate: string
  durationMinutes: number
  chargeableMinutes: number
  actualSeconds: number | ''
  description: string
  chargeBasis: 'hourly' | 'fixed_fee' | 'no_charge'
  hourlyRate: Money
  amount: Money
  adjustmentTotal: Money
  billableAmount: Money
  status: 'open' | 'written_off'
  writeOffReason: string
  billingState: BillingState
  invoiceId: number | ''
  invoiceNumber: string
  version: number
  adjustments?: TimeAdjustment[]
}

export interface TimeFilters {
  matterId?: number
  mine?: boolean
  state?: '' | BillingState
  from?: string
  to?: string
}

export async function listTime(
  filters: TimeFilters,
  page = 1,
  perPage = 25,
): Promise<{ items: TimeEntry[]; meta: PageMeta }> {
  const res = await api.get<TimeEntry[]>(`/time-entries${query({ ...filters, page, perPage })}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}

export interface TimeInput {
  matterId: number
  durationMinutes: number
  description: string
  workDate?: string
  chargeable?: boolean
}

export const recordTime = async (input: TimeInput) =>
  (await api.post<TimeEntry>('/time-entries', input)).data
/** Only unbilled time. Anything but the description prices it again at the rate in force that day. */
export const updateTime = async (
  id: number,
  input: Partial<Omit<TimeInput, 'matterId'>> & { version: number },
) => (await api.patch<TimeEntry>(`/time-entries/${id}`, input)).data
export const getTime = async (id: number) => (await api.get<TimeEntry>(`/time-entries/${id}`)).data
export const writeOffTime = async (id: number, reason: string, version: number) =>
  (await api.post<TimeEntry>(`/time-entries/${id}/writeoff`, { reason, version })).data
export const adjustTime = async (
  id: number,
  input: { amountChange: string; reason: string; version: number },
) => (await api.post<TimeEntry>(`/time-entries/${id}/adjust`, input)).data

export interface Timer {
  id: number
  staffId: number
  matterId: number
  description: string
  startedAt: string
  /** Its matter was walled off from the user after it started: only stopping is offered. */
  matterHidden?: boolean
}

/** The running timer, or null. */
export async function runningTimer(): Promise<Timer | null> {
  const found = (await api.get<Timer | Record<string, never>>('/timers')).data
  return found && 'id' in found ? (found as Timer) : null
}
export const startTimer = async (matterId: number, description?: string) =>
  (await api.post<Timer>('/timers', { matterId, description })).data
export const stopTimer = async (id: number) =>
  (await api.post<TimeEntry>(`/timers/${id}/stop`, {})).data

// ---- disbursements -------------------------------------------------------------------

export type PaidFrom = 'firm' | 'trust' | 'client'
export const PAID_FROM: PaidFrom[] = ['firm', 'trust', 'client']
export type TaxCode = 'gst' | 'gst_free'

export interface Disbursement {
  id: number
  matterId: number
  incurredOn: string
  description: string
  supplier: string
  amountExGst: Money
  taxCode: TaxCode
  gstAmount: Money
  paidFrom: PaidFrom
  status: 'open' | 'written_off'
  billingState: BillingState
  invoiceId: number | ''
  invoiceNumber: string
  version: number
}

export async function listDisbursements(
  matterId: number,
  page = 1,
  perPage = 50,
): Promise<{ items: Disbursement[]; meta: PageMeta }> {
  const res = await api.get<Disbursement[]>(`/disbursements${query({ matterId, page, perPage })}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}
export const createDisbursement = async (input: {
  matterId: number
  incurredOn: string
  description: string
  amountExGst: string
  paidFrom: PaidFrom
  supplier?: string
  taxCode?: TaxCode
  gstAmount?: string
}) => (await api.post<Disbursement>('/disbursements', input)).data

// ---- what can go on a bill -------------------------------------------------------------

/** A matter's unbilled charges that an invoice can take. */
export interface UnbilledWork {
  time: TimeEntry[]
  disbursements: Disbursement[]
}

async function everyPage<T>(path: (page: number) => string): Promise<T[]> {
  const found: T[] = []
  for (let page = 1; ; page++) {
    const res = await api.get<T[]>(path(page))
    found.push(...res.data)
    if (!(res.meta as unknown as PageMeta).hasNext) return found
  }
}

/**
 * All of it, oldest first, as it would be billed. Fixed-fee and
 * non-chargeable time is left out: the API refuses it on an invoice.
 */
export async function unbilledWork(matterId: number): Promise<UnbilledWork> {
  const filters = { matterId, state: 'unbilled', perPage: 100 }
  const [time, disbursements] = await Promise.all([
    everyPage<TimeEntry>((page) => `/time-entries${query({ ...filters, page })}`),
    everyPage<Disbursement>((page) => `/disbursements${query({ ...filters, page })}`),
  ])
  return {
    time: time.filter((entry) => entry.chargeBasis === 'hourly').reverse(),
    disbursements: disbursements.filter((cost) => cost.paidFrom === 'firm').reverse(),
  }
}

/** The charges chosen for an invoice. An empty list is left out: the API refuses one. */
export interface ChosenCharges {
  timeEntryIds?: number[]
  disbursementIds?: number[]
}
export function chosenCharges(time: number[], disbursements: number[]): ChosenCharges {
  return {
    ...(time.length ? { timeEntryIds: time } : {}),
    ...(disbursements.length ? { disbursementIds: disbursements } : {}),
  }
}

// ---- invoices ------------------------------------------------------------------------

export interface InvoiceLine {
  id: number
  kind: 'time' | 'disbursement' | 'fee' | 'other'
  description: string
  workDate: string
  minutes: number | ''
  amountExGst: Money
  taxCode: TaxCode
  gstAmount: Money
  timeEntryId: number | ''
  disbursementId: number | ''
}

export interface CreditNote {
  id: number
  creditNumber: string
  issuedOn: string
  amountExGst: Money
  gstAmount: Money
  total: Money
  reason: string
  createdByName: string
}

export interface InvoicePayment {
  id: number
  paymentId: number
  amount: Money
  receivedOn: string
  paymentMethod: PaymentMethod
  paymentStatus: 'received' | 'reversed'
}

/** `sending`: it is not known whether it went. `logged`: a development server, nothing was sent. */
export type InvoiceEmailStatus = 'sending' | 'sent' | 'logged' | 'failed'

export interface InvoiceEmail {
  id: number
  invoiceId: number
  sentTo: string
  copiedTo: string
  replyTo: string
  subject: string
  body: string
  status: InvoiceEmailStatus
  fileName: string
  sentByName: string
  createdAt: string
}

export interface Invoice {
  id: number
  matterId: number
  matterNumber: string
  matterTitle: string
  invoiceNumber: string
  status: 'draft' | 'issued'
  billToClientId: number | ''
  billToName: string
  gstRate: Money
  issuedOn: string
  dueOn: string
  subtotalExGst: Money
  gstTotal: Money
  total: Money
  paid: Money
  credited: Money
  outstanding: Money
  notes: string
  issuedByName: string
  createdByName: string
  version: number
  lines?: InvoiceLine[]
  creditNotes?: CreditNote[]
  payments?: InvoicePayment[]
  emails?: InvoiceEmail[]
}

export interface InvoiceFilters {
  matterId?: number
  status?: '' | 'draft' | 'issued'
  unpaid?: boolean
}

export async function listInvoices(
  filters: InvoiceFilters,
  page = 1,
  perPage = 25,
): Promise<{ items: Invoice[]; meta: PageMeta }> {
  const res = await api.get<Invoice[]>(`/invoices${query({ ...filters, page, perPage })}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}

/** What clients owe on the invoices this user may see. Overdue: due before today. */
export interface InvoiceTotals {
  today: string
  count: number
  outstanding: Money
  overdueCount: number
  overdue: Money
}
export const invoiceTotals = async () => (await api.get<InvoiceTotals>('/invoice-totals')).data

export const getInvoice = async (id: number) => (await api.get<Invoice>(`/invoices/${id}`)).data
export const createInvoice = async (input: {
  matterId: number
  includeUnbilled?: boolean
  timeEntryIds?: number[]
  disbursementIds?: number[]
  dueOn?: string
  notes?: string
}) => (await api.post<Invoice>('/invoices', input)).data
export const updateInvoice = async (
  id: number,
  input: { dueOn?: string; notes?: string; version: number },
) => (await api.patch<Invoice>(`/invoices/${id}`, input)).data
export const discardInvoice = async (id: number) => {
  await api.delete<null>(`/invoices/${id}`)
}
export const chargeInvoice = async (id: number, input: ChosenCharges) =>
  (await api.post<Invoice>(`/invoices/${id}/charge`, input)).data
export const addInvoiceLine = async (
  id: number,
  input: { description: string; amountExGst: string; kind?: 'fee' | 'other'; taxCode?: TaxCode },
) => (await api.post<Invoice>(`/invoices/${id}/line`, input)).data
export const dropInvoiceLine = async (id: number, lineId: number) =>
  (await api.post<Invoice>(`/invoices/${id}/dropline`, { lineId })).data

/**
 * Issue a draft. `key` should be made once per attempt the user starts, and
 * sent again on a retry, so the invoice is issued once.
 */
export async function issueInvoice(
  id: number,
  version: number,
  key: string,
  dueOn?: string,
): Promise<Invoice> {
  const res = await apiRequest<Invoice>(`/invoices/${id}/issue`, {
    method: 'POST',
    headers: { 'Idempotency-Key': key },
    body: JSON.stringify({ version, dueOn }),
  })
  return res.data
}
export const creditInvoice = async (id: number, amount: string, reason: string) =>
  (await api.post<Invoice>(`/invoices/${id}/credit`, { amount, reason })).data

// ---- an invoice as a PDF, and emailing it ------------------------------------------------

export const downloadInvoice = (id: number) => saveDownload(`/invoice-pdfs/${id}`)
/** The PDF an email carried, as it was sent. */
export const downloadSentInvoice = (emailId: number) =>
  saveDownload(`/invoice-email-files/${emailId}`)

/** What the email would say, for the sender to check. */
export interface InvoiceEmailDraft {
  invoiceId: number
  to: string
  addresses: string[]
  subject: string
  body: string
  fileName: string
  canSend: boolean
}
export const draftInvoiceEmail = async (id: number) =>
  (await api.get<InvoiceEmailDraft>(`/invoice-email-drafts/${id}`)).data

/** Email an issued invoice once: send the same key again on a retry of the same attempt. */
export async function emailInvoice(
  id: number,
  input: { to: string; cc?: string; subject: string; body: string },
  key: string,
): Promise<InvoiceEmail> {
  const res = await apiRequest<InvoiceEmail>(`/invoices/${id}/email`, {
    method: 'POST',
    headers: { 'Idempotency-Key': key },
    body: JSON.stringify(input),
  })
  return res.data
}

/** How an email's status looks as a tag. */
export function emailBadge(status: InvoiceEmailStatus): { label: string; severity: string } {
  switch (status) {
    case 'sent':
      return { label: 'Sent', severity: 'success' }
    case 'failed':
      return { label: 'Not sent', severity: 'danger' }
    case 'logged':
      return { label: 'Test only, not sent', severity: 'secondary' }
    default:
      return { label: 'Not confirmed', severity: 'warn' }
  }
}

/** What the firm prints on its invoices. `version` is 0 until it first saves them. */
export interface InvoiceSettings {
  legalName: string
  abn: string
  heading: string
  paymentDetails: string
  closingText: string
  version: number
}
export const getInvoiceSettings = async () =>
  (await api.get<InvoiceSettings>('/invoice-settings')).data
export const saveInvoiceSettings = async (input: InvoiceSettings) =>
  (await api.patch<InvoiceSettings>('/invoice-settings', input)).data

// ---- payments ------------------------------------------------------------------------

/** 'trust' marks a payment of legal costs withdrawn from trust: recorded from the trust ledger, never chosen here. */
export type PaymentMethod = 'eft' | 'card' | 'cheque' | 'cash' | 'other' | 'trust'
export const PAYMENT_METHODS: PaymentMethod[] = ['eft', 'card', 'cheque', 'cash', 'other']

export interface PaymentAllocation {
  id: number
  invoiceId: number
  invoiceNumber: string
  matterId: number
  amount: Money
}

export interface Payment {
  id: number
  receivedOn: string
  amount: Money
  paymentMethod: PaymentMethod
  reference: string
  payerName: string
  note: string
  status: 'received' | 'reversed'
  reversalReason: string
  allocated: Money
  unallocated: Money
  version: number
  allocations?: PaymentAllocation[]
}

export async function listPayments(
  filters: { status?: string; unallocated?: boolean },
  page = 1,
  perPage = 25,
): Promise<{ items: Payment[]; meta: PageMeta }> {
  const res = await api.get<Payment[]>(`/payments${query({ ...filters, page, perPage })}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}

export interface PaymentInput {
  receivedOn: string
  amount: string
  paymentMethod: PaymentMethod
  reference?: string
  payerName?: string
  note?: string
  allocations?: { invoiceId: number; amount: string }[]
}

/** Record a payment once: send the same key again on a retry. */
export async function recordPayment(input: PaymentInput, key: string): Promise<Payment> {
  const res = await apiRequest<Payment>('/payments', {
    method: 'POST',
    headers: { 'Idempotency-Key': key },
    body: JSON.stringify(input),
  })
  return res.data
}
export const allocatePayment = async (id: number, invoiceId: number, amount: string) =>
  (await api.post<Payment>(`/payments/${id}/allocate`, { invoiceId, amount })).data
export const reversePayment = async (id: number, reason: string, version: number) =>
  (await api.post<Payment>(`/payments/${id}/reverse`, { reason, version })).data

// ---- a matter at a glance ------------------------------------------------------------

export interface MatterBilling {
  matterId: number
  estimate: CostEstimate | Record<string, never>
  agreement: CostAgreement | Record<string, never>
  chargingRule: ChargingRule | Record<string, never>
  unbilledTimeCount: number
  unbilledTime: Money
  unbilledDisbursementCount: number
  unbilledDisbursements: Money
  billed: Money
  paid: Money
  credited: Money
  outstanding: Money
  costsToDateExGst: Money
  overEstimate: boolean
  estimateUsedPercent: number | ''
}

export const matterBilling = async (matterId: number) =>
  (await api.get<MatterBilling>(`/matter-billing/${matterId}`)).data
