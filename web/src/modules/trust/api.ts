import { api, apiRequest } from '@/api/client'
import type { PageMeta } from '@/api/types'
import type { Money } from '@/modules/billing/api'

/**
 * Trust accounting: general trust accounts, a ledger for each person for
 * each matter, receipts, payments and transfers, written authorities,
 * reversals, monthly reconciliations and trust statements.
 *
 * Amounts travel as strings with two decimals and the server does all the
 * arithmetic. Every posting sends an Idempotency-Key, so a double click or
 * a retry after a dropped connection posts once.
 */

export { formatMoney, labelOf, newIdempotencyKey } from '@/modules/billing/api'

function query(params: Record<string, string | number | boolean | undefined>): string {
  const parts = Object.entries(params)
    .filter(([, value]) => value !== undefined && value !== '' && value !== false)
    .map(([key, value]) => `${key}=${encodeURIComponent(String(value))}`)
  return parts.length ? `?${parts.join('&')}` : ''
}

/** POST once: the same key again on a retry answers with the first result. */
async function postOnce<T>(path: string, payload: unknown, key: string): Promise<T> {
  const res = await apiRequest<T>(path, {
    method: 'POST',
    headers: { 'Idempotency-Key': key },
    body: JSON.stringify(payload),
  })
  return res.data
}

/** Today in Sydney as yyyy-mm-dd. */
export const sydneyToday = () =>
  new Date().toLocaleDateString('en-CA', { timeZone: 'Australia/Sydney' })

/** The last day of the month before the given day: the latest period that can be reconciled. */
export function lastMonthEnd(day: string = sydneyToday()): string {
  const [year = 1970, month = 1] = day.split('-').map(Number)
  const end = new Date(Date.UTC(year, month - 1, 0))
  return end.toISOString().slice(0, 10)
}

/** True when the amount is below nothing: "-0.01" is, "0.00" is not. */
export const isDebit = (amount: Money) => Number(amount) < 0

// ---- accounts ------------------------------------------------------------------------

export interface TrustAccount {
  id: number
  accountKind: 'general'
  accountName: string
  institutionName: string
  bsb: string
  accountNumber: string
  openedOn: string
  closedOn: string
  status: 'open' | 'closed'
  note: string
  version: number
}

export const listAccounts = async () => (await api.get<TrustAccount[]>('/trust-accounts')).data
export const createAccount = async (input: {
  accountName: string
  institutionName: string
  bsb: string
  accountNumber: string
  openedOn: string
  note?: string
}) => (await api.post<TrustAccount>('/trust-accounts', input)).data
export const updateAccount = async (
  id: number,
  input: { accountName?: string; institutionName?: string; note?: string; version: number },
) => (await api.put<TrustAccount>(`/trust-accounts/${id}`, input)).data
export const closeAccount = async (id: number, version: number, closedOn?: string) =>
  (await api.post<TrustAccount>(`/trust-accounts/${id}/close`, { version, closedOn })).data

// ---- ledgers -------------------------------------------------------------------------

export type TransactionKind = 'receipt' | 'payment' | 'transfer'

export interface LedgerEntry {
  entryId: number
  transactionId: number
  kind: TransactionKind
  transactionNumber: number
  transactionDate: string
  paymentForm: string
  counterpartyName: string
  counterpartyReference: string
  purpose: string
  /** The other ledger is on a matter you cannot see, so the purpose is withheld. */
  purposeHidden: boolean
  status: 'posted' | 'reversed'
  isReversal: boolean
  amount: Money
  balance: Money
}

export interface TrustLedger {
  id: number
  trustAccountId: number
  accountName: string
  ledgerNumber: number
  matterId: number
  matterNumber: string
  matterTitle: string
  clientId: number | ''
  personName: string
  personAddress: string
  matterDescription: string
  status: 'open' | 'closed'
  closedOn: string
  balance: Money
  version: number
  openingBalance?: Money
  closingBalance?: Money
  entries?: LedgerEntry[]
  authorities?: TrustAuthority[]
  statements?: TrustStatement[]
}

export interface LedgerFilters {
  trustAccountId?: number
  matterId?: number
  status?: string
  inDebit?: boolean
  nonZero?: boolean
}

export async function listLedgers(
  filters: LedgerFilters,
  page = 1,
  perPage = 25,
): Promise<{ items: TrustLedger[]; meta: PageMeta }> {
  const res = await api.get<TrustLedger[]>(`/trust-ledgers${query({ ...filters, page, perPage })}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}

/** What is held in trust, counting only ledgers of matters this user may see. */
export interface TrustTotals {
  held: Money
  /** Ledgers below nothing: the total hides them. */
  inDebit: number
  accounts: {
    trustAccountId: number
    accountName: string
    held: Money
    ledgers: number
    inDebit: number
  }[]
}
export const trustTotals = async () => (await api.get<TrustTotals>('/trust-totals')).data

export const getLedger = async (id: number, period: { from?: string; to?: string } = {}) =>
  (await api.get<TrustLedger>(`/trust-ledgers/${id}${query(period)}`)).data
export const createLedger = async (input: {
  trustAccountId: number
  matterId: number
  personName: string
  personAddress: string
  clientId?: number
  matterDescription?: string
}) => (await api.post<TrustLedger>('/trust-ledgers', input)).data
export const closeLedger = async (id: number, version: number) =>
  (await api.post<TrustLedger>(`/trust-ledgers/${id}/close`, { version })).data

// ---- transactions --------------------------------------------------------------------

export const RECEIPT_FORMS = ['eft', 'direct_deposit', 'cheque', 'cash', 'other'] as const
export const PAYMENT_FORMS = ['eft', 'cheque'] as const

export interface TrustEntry {
  id: number
  ledgerId: number
  ledgerNumber: number
  personName: string
  matterId: number
  matterNumber: string
  amount: Money
}

export interface TrustTransaction {
  id: number
  trustAccountId: number
  kind: TransactionKind
  transactionNumber: number
  transactionDate: string
  amount: Money
  paymentForm: string
  counterpartyName: string
  counterpartyReference: string
  drawerName: string
  drawerBank: string
  drawerBranch: string
  depositedOn: string
  purpose: string
  authorityId: number | ''
  invoiceId: number | ''
  officePaymentId: number | ''
  reversesId: number | ''
  reversedById: number | ''
  status: 'posted' | 'reversed'
  preparedByName: string
  authorisedByName: string
  /** The day it was entered, the last day it should have been, and whether it missed it. */
  recordedOn: string
  recordBy: string
  recordedLate: boolean
  version: number
  entries?: TrustEntry[]
  /** Only on the answer to a posting: ledgers it left below nothing. */
  ledgersInDebit?: { ledgerId: number; ledgerNumber: number; balance: Money }[]
}

export async function listTransactions(
  filters: {
    trustAccountId?: number
    ledgerId?: number
    kind?: string
    from?: string
    to?: string
  },
  page = 1,
  perPage = 25,
): Promise<{ items: TrustTransaction[]; meta: PageMeta }> {
  const res = await api.get<TrustTransaction[]>(
    `/trust-transactions${query({ ...filters, page, perPage })}`,
  )
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}
export const getTransaction = async (id: number) =>
  (await api.get<TrustTransaction>(`/trust-transactions/${id}`)).data

export interface ReceiptInput {
  ledgerId: number
  amount: string
  receivedOn: string
  paymentForm: string
  payerName: string
  purpose: string
  reference?: string
  drawerName?: string
  drawerBank?: string
  drawerBranch?: string
  depositedOn?: string
}
export const recordReceipt = (input: ReceiptInput, key: string) =>
  postOnce<TrustTransaction>('/trust-receipts', input, key)

export interface PaymentInput {
  ledgerId: number
  amount: string
  paidOn: string
  paymentForm: string
  payeeName: string
  reference: string
  purpose: string
  authorityId: number
  invoiceId?: number
}

/** A payment one person prepared. It is posted only when someone else authorises it. */
export interface TrustPayment extends Omit<PaymentInput, 'invoiceId'> {
  id: number
  ledgerNumber: number
  personName: string
  matterId: number
  matterNumber: string
  trustAccountId: number
  invoiceId: number | ''
  status: 'pending' | 'authorised' | 'rejected'
  recordBy: string
  preparedByUserId: number | ''
  preparedByName: string
  decidedByName: string
  rejectedReason: string
  transactionId: number | ''
  version: number
}

export const preparePayment = (input: PaymentInput, key: string) =>
  postOnce<TrustPayment>('/trust-payments', input, key)
export async function listPayments(
  filters: { status?: string; ledgerId?: number },
  page = 1,
  perPage = 25,
): Promise<{ items: TrustPayment[]; meta: PageMeta }> {
  const res = await api.get<TrustPayment[]>(
    `/trust-payments${query({ ...filters, page, perPage })}`,
  )
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}
export const authorisePayment = async (id: number, version: number) =>
  (await api.post<TrustTransaction>(`/trust-payments/${id}/authorise`, { version })).data
export const rejectPayment = async (id: number, reason: string, version: number) =>
  (await api.post<TrustPayment>(`/trust-payments/${id}/reject`, { reason, version })).data

export interface TransferInput {
  fromLedgerId: number
  toLedgerId: number
  amount: string
  transferredOn: string
  purpose: string
  authorityId: number
}
export const recordTransfer = (input: TransferInput, key: string) =>
  postOnce<TrustTransaction>('/trust-transfers', input, key)

export const reverseTransaction = (
  id: number,
  input: { reason: string; version: number; reversedOn?: string },
  key: string,
) => postOnce<TrustTransaction>(`/trust-transactions/${id}/reverse`, input, key)

// ---- authorities ---------------------------------------------------------------------

export const AUTHORITY_BASES = [
  'costs_bill',
  'costs_instruction',
  'client_direction',
  'reimbursement',
  'other_written',
] as const
export type AuthorityBasis = (typeof AUTHORITY_BASES)[number]

export const BASIS_LABELS: Record<AuthorityBasis, string> = {
  costs_bill: 'Legal costs on a bill given',
  costs_instruction: 'Legal costs on written instructions',
  client_direction: "Client's written direction",
  reimbursement: 'Reimbursement of money paid for the client',
  other_written: 'Other written authority',
}

export interface TrustAuthority {
  id: number
  ledgerId: number
  basis: AuthorityBasis
  invoiceId: number | ''
  billGivenOn: string
  documentId: number | ''
  givenByName: string
  givenOn: string
  effectiveOn: string
  amountLimit: Money
  used: Money
  remaining: Money
  payeeName: string
  description: string
  status: 'active' | 'revoked'
  revokedReason: string
  version: number
}

export const listAuthorities = async (ledgerId: number) =>
  (await api.get<TrustAuthority[]>(`/trust-authorities${query({ ledgerId })}`)).data
export const createAuthority = async (input: {
  ledgerId: number
  basis: AuthorityBasis
  givenByName: string
  givenOn: string
  amountLimit: string
  description: string
  effectiveOn?: string
  payeeName?: string
  invoiceId?: number
  billGivenOn?: string
  documentId?: number
}) => (await api.post<TrustAuthority>('/trust-authorities', input)).data
export const revokeAuthority = async (id: number, reason: string, version: number) =>
  (await api.post<TrustAuthority>(`/trust-authorities/${id}/revoke`, { reason, version })).data

// ---- reconciliations -----------------------------------------------------------------

export interface TrustPosition {
  trustAccountId: number
  periodEnd: string
  cashBookBalance: Money
  ledgerTrialBalance: Money
  ledgersInDebit: number
}

export interface TrustReconciliation extends TrustPosition {
  id: number
  statementBalance: Money
  outstandingDeposits: Money
  unpresentedPayments: Money
  otherAdjustments: Money
  adjustmentsNote: string
  adjustedBankBalance: Money
  balanced: boolean
  preparedOn: string
  dueOn: string
  preparedLate: boolean
  preparedByUserId: number
  preparedByName: string
  reviewedAt: string
  reviewedByName: string
  reviewNote: string
  version: number
}

export const trustPosition = async (trustAccountId: number, periodEnd: string) =>
  (await api.get<TrustPosition>(`/trust-positions${query({ trustAccountId, periodEnd })}`)).data
export const listReconciliations = async (trustAccountId?: number) =>
  (await api.get<TrustReconciliation[]>(`/trust-reconciliations${query({ trustAccountId })}`)).data
export const createReconciliation = async (input: {
  trustAccountId: number
  periodEnd: string
  statementBalance: string
  outstandingDeposits?: string
  unpresentedPayments?: string
  otherAdjustments?: string
  adjustmentsNote?: string
}) => (await api.post<TrustReconciliation>('/trust-reconciliations', input)).data
export const reviewReconciliation = async (id: number, version: number, note?: string) =>
  (await api.post<TrustReconciliation>(`/trust-reconciliations/${id}/review`, { version, note }))
    .data

// ---- settings ------------------------------------------------------------------------

export interface TrustSettings {
  /** The person who prepared a payment may authorise it too. */
  soleAuthoriser: boolean
}

export const trustSettings = async () => (await api.get<TrustSettings>('/trust-settings')).data
export const saveTrustSettings = async (soleAuthoriser: boolean) =>
  (await api.put<TrustSettings>('/trust-settings', { soleAuthoriser })).data

// ---- deadlines -----------------------------------------------------------------------

export interface TrustDeadlines {
  today: string
  /** Whether the firm has listed any holiday this year: with none, due dates fall early. */
  holidaysRecorded: boolean
  reconciliations: {
    trustAccountId: number
    accountName: string
    periodEnd: string
    dueOn: string
    overdue: boolean
  }[]
}

export const trustDeadlines = async () => (await api.get<TrustDeadlines>('/trust-deadlines')).data

export interface TrustHoliday {
  id: number
  holidayOn: string
  name: string
}

export const listHolidays = async () => (await api.get<TrustHoliday[]>('/trust-holidays')).data
export const addHoliday = async (holidayOn: string, name: string) =>
  (await api.post<TrustHoliday>('/trust-holidays', { holidayOn, name })).data
export const removeHoliday = async (id: number) => {
  await api.delete<null>(`/trust-holidays/${id}`)
}

// ---- statements ----------------------------------------------------------------------

export const STATEMENT_REASONS = ['completion', 'request', 'annual', 'other'] as const

export interface TrustStatement {
  id: number
  ledgerId: number
  periodFrom: string
  periodTo: string
  reason: (typeof STATEMENT_REASONS)[number]
  issuedOn: string
  sentToName: string
  openingBalance: Money
  closingBalance: Money
  entryCount: number
  createdByName: string
}

export const recordStatement = async (input: {
  ledgerId: number
  periodFrom: string
  periodTo: string
  reason: string
  issuedOn?: string
  sentToName?: string
}) => (await api.post<TrustStatement>('/trust-statements', input)).data

// ---- a matter at a glance ------------------------------------------------------------

export interface MatterTrust {
  matterId: number
  ledgers: TrustLedger[]
  held: Money
}

export const matterTrust = async (matterId: number) =>
  (await api.get<MatterTrust>(`/matter-trust/${matterId}`)).data
