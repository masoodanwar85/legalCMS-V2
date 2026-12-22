import { api, saveDownload } from '@/api/client'
import type { Money } from '@/modules/billing/api'

// ---- unpaid bills by age -----------------------------------------------------------------

/** How long past its due date a bill is. */
export type AgeBand = 'notDue' | 'days1to30' | 'days31to60' | 'days61to90' | 'over90'
export type AgeTotals = Record<AgeBand | 'total', Money>

export const AGE_BANDS: { key: AgeBand; label: string }[] = [
  { key: 'notDue', label: 'Not yet due' },
  { key: 'days1to30', label: '1 to 30 days' },
  { key: 'days31to60', label: '31 to 60 days' },
  { key: 'days61to90', label: '61 to 90 days' },
  { key: 'over90', label: 'Over 90 days' },
]

export interface UnpaidInvoice {
  id: number
  invoiceNumber: string
  matterId: number
  matterNumber: string
  matterTitle: string
  issuedOn: string
  dueOn: string
  daysOverdue: number
  band: AgeBand
  total: Money
  outstanding: Money
}

export interface UnpaidClient {
  /** Empty when the invoice is no longer linked to a client. */
  clientId: number | ''
  clientName: string
  totals: AgeTotals
  invoices: UnpaidInvoice[]
}

export interface UnpaidBills {
  today: string
  invoiceCount: number
  totals: AgeTotals
  clients: UnpaidClient[]
}

export const unpaidBills = async () => (await api.get<UnpaidBills>('/unpaid-bills-report')).data
export const downloadUnpaidBills = () => saveDownload('/unpaid-bills-report?file=xlsx')

// ---- time per person ---------------------------------------------------------------------

/**
 * Minutes are rounded up to the billing unit, as on every other screen, except
 * `workedMinutes`. The four kinds of minutes add up to `minutes`, and the four
 * amounts to `amount`.
 */
export interface TimeTotals {
  entries: number
  workedMinutes: number
  minutes: number
  hourlyMinutes: number
  fixedFeeMinutes: number
  noChargeMinutes: number
  writtenOffMinutes: number
  amount: Money
  unbilledAmount: Money
  reservedAmount: Money
  billedAmount: Money
  writtenOffAmount: Money
}

export interface MatterTime extends TimeTotals {
  matterId: number
  matterNumber: string
  matterTitle: string
}

export interface PersonTime extends TimeTotals {
  staffId: number
  staffName: string
  matters: MatterTime[]
}

export interface TimeReport {
  today: string
  from: string
  to: string
  totals: TimeTotals
  people: PersonTime[]
}

/** First and last days, `yyyy-mm-dd`, both included. */
export interface Period {
  from: string
  to: string
}

const periodQuery = ({ from, to }: Period) => new URLSearchParams({ from, to }).toString()

export const timeReport = async (period: Period) =>
  (await api.get<TimeReport>(`/time-report?${periodQuery(period)}`)).data
export const downloadTimeReport = (period: Period) =>
  saveDownload(`/time-report?${periodQuery(period)}&file=xlsx`)

export type PeriodName = 'this-month' | 'last-month' | 'this-year' | 'last-year'

export const PERIODS: { label: string; value: PeriodName }[] = [
  { label: 'This month', value: 'this-month' },
  { label: 'Last month', value: 'last-month' },
  { label: 'This financial year', value: 'this-year' },
  { label: 'Last financial year', value: 'last-year' },
]

const pad = (n: number) => String(n).padStart(2, '0')

/** A named period, the current ones up to today. The financial year starts on 1 July. */
export function periodOf(name: PeriodName, today: string): Period {
  const year = Number(today.slice(0, 4))
  const month = Number(today.slice(5, 7))
  const july = month >= 7 ? year : year - 1

  switch (name) {
    case 'this-month':
      return { from: `${today.slice(0, 8)}01`, to: today }
    case 'last-month': {
      const [y, m] = month === 1 ? [year - 1, 12] : [year, month - 1]
      // Day 0 of the next month is the last day of this one.
      const last = new Date(Date.UTC(y, m, 0)).getUTCDate()
      return { from: `${y}-${pad(m)}-01`, to: `${y}-${pad(m)}-${pad(last)}` }
    }
    case 'this-year':
      return { from: `${july}-07-01`, to: today }
    case 'last-year':
      return { from: `${july - 1}-07-01`, to: `${july}-06-30` }
  }
}

// ---- matters by status -------------------------------------------------------------------

export type MatterGrouping = 'lawyer' | 'type' | 'area' | 'stage'

/** `none` names the matters that have no lawyer, type, area or stage. */
export const MATTER_GROUPINGS: { value: MatterGrouping; label: string; none: string }[] = [
  { value: 'lawyer', label: 'Responsible lawyer', none: 'No responsible lawyer' },
  { value: 'type', label: 'Matter type', none: 'No matter type' },
  { value: 'area', label: 'Practice area', none: 'No practice area' },
  { value: 'stage', label: 'Stage', none: 'No stage' },
]

export interface StatusCounts {
  open: number
  onHold: number
  closed: number
  total: number
}

export interface MatterGroupCounts extends StatusCounts {
  /** 0 for the matters with none. */
  id: number
  name: string
}

export interface MattersReport {
  today: string
  by: MatterGrouping
  totals: StatusCounts
  groups: MatterGroupCounts[]
}

export const mattersReport = async (by: MatterGrouping) =>
  (await api.get<MattersReport>(`/matters-report?by=${by}`)).data
export const downloadMattersReport = (by: MatterGrouping) =>
  saveDownload(`/matters-report?by=${by}&file=xlsx`)
