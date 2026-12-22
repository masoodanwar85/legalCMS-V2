import { describe, expect, it } from 'vitest'
import {
  addDays,
  appearingOptions,
  byDay,
  canVerify,
  canVerifyObligation,
  deadlineBadge,
  labelOf,
  listingHistory,
  whenOf,
  zoneLabel,
  type CalendarItem,
  type Hearing,
} from '../api'

const item = (date: string, id: number): CalendarItem => ({
  type: 'event',
  id,
  title: `Item ${id}`,
  kind: 'meeting',
  date,
  time: '',
  endDate: '',
  endTime: '',
  timezone: 'Australia/Sydney',
  location: '',
  status: '',
  matterId: '',
  matterNumber: '',
  proceedingId: '',
  detail: '',
})

const hearing = (id: number, from: number | '', status: Hearing['status']): Hearing => ({
  id,
  proceedingId: 1,
  kind: 'directions',
  listedOn: `2027-01-0${id}`,
  listedTime: '',
  timezone: 'Australia/Sydney',
  location: '',
  judicialOfficer: '',
  appearingStaffId: '',
  status,
  adjournedFromHearingId: from,
  adjournmentReason: '',
  outcome: '',
  version: 1,
})

const everything = () => true
const nothing = () => false

describe('legal dates', () => {
  it('shows a date as set, naming the zone only when it is not the home zone', () => {
    expect(whenOf('2027-03-01', '16:00', 'Australia/Sydney')).toBe('2027-03-01 16:00')
    expect(whenOf('2027-03-01', '16:00', 'Australia/Perth')).toBe('2027-03-01 16:00 (Perth)')
    expect(whenOf('2027-03-01', '', 'Australia/Lord_Howe')).toBe('2027-03-01 (Lord Howe)')
    expect(whenOf('', '10:00', 'Australia/Perth')).toBe('')
  })

  it('names zones plainly', () => {
    expect(zoneLabel('Australia/Broken_Hill')).toBe('Broken Hill')
  })

  it('adds days across month ends without going through UTC', () => {
    expect(addDays('2027-01-30', 3)).toBe('2027-02-02')
    expect(addDays('2027-03-01', -1)).toBe('2027-02-28')
  })
})

describe('deadlines', () => {
  it('badges by status first, then by how soon it is due', () => {
    expect(deadlineBadge({ status: 'met', dueState: 'overdue' })?.label).toBe('Met')
    expect(deadlineBadge({ status: 'vacated', dueState: 'none' })?.label).toBe('Vacated')
    expect(deadlineBadge({ status: 'open', dueState: 'overdue' })?.severity).toBe('danger')
    expect(deadlineBadge({ status: 'open', dueState: 'upcoming' })).toBeNull()
  })

  it('lets only a second person with the permission verify', () => {
    const open = { status: 'open' as const, verified: false, dateSetByUserId: 7 as number | '' }
    expect(canVerify(open, 8, everything)).toBe(true)
    expect(canVerify(open, 7, everything)).toBe(false)
    expect(canVerify(open, 8, nothing)).toBe(false)
    expect(canVerify({ ...open, verified: true }, 8, everything)).toBe(false)
    expect(canVerify({ ...open, status: 'met' }, 8, everything)).toBe(false)
  })

  it('applies the same rule to court order obligations, until scheduled', () => {
    const ob = { verifiedAt: '', recordedByUserId: 7 as number | '', deadlineId: '' as number | '' }
    expect(canVerifyObligation(ob, 8, everything)).toBe(true)
    expect(canVerifyObligation(ob, 7, everything)).toBe(false)
    expect(canVerifyObligation({ ...ob, deadlineId: 3 }, 8, everything)).toBe(false)
  })

  it('labels sources and roles readably', () => {
    expect(labelOf('court_rules')).toBe('Court rules')
    expect(labelOf('cross_claimant')).toBe('Cross-claimant')
    expect(labelOf('final_hearing')).toBe('Final hearing')
  })
})

describe('calendar', () => {
  it('groups items by day in the order given', () => {
    const days = byDay([item('2027-01-01', 1), item('2027-01-01', 2), item('2027-01-03', 3)])
    expect(days.map((d) => d.date)).toEqual(['2027-01-01', '2027-01-03'])
    expect(days[0]?.items.map((i) => i.id)).toEqual([1, 2])
  })
})

describe('hearings', () => {
  it('traces a listing back through every adjournment', () => {
    const all = [hearing(1, '', 'adjourned'), hearing(2, 1, 'adjourned'), hearing(3, 2, 'listed')]
    expect(listingHistory(all, 3).map((h) => h.id)).toEqual([1, 2, 3])
    expect(listingHistory(all, 1).map((h) => h.id)).toEqual([1])
  })

  it('stops on a loop rather than hanging', () => {
    const looped = [hearing(1, 2, 'adjourned'), hearing(2, 1, 'adjourned')]
    expect(listingHistory(looped, 1)).toHaveLength(2)
  })

  it('offers the staff, and keeps whoever is already going even if they have left', () => {
    const staff = [{ id: 5, displayName: 'Ana' }]
    const going = { ...hearing(1, '', 'listed'), appearingStaffId: 9, appearingName: 'Lee' }
    expect(appearingOptions(staff)).toEqual([{ label: 'Ana', value: 5 }])
    expect(appearingOptions(staff, hearing(1, '', 'listed'))).toHaveLength(1)
    expect(appearingOptions(staff, { ...going, appearingStaffId: 5 })).toHaveLength(1)
    expect(appearingOptions(staff, going)).toEqual([
      { label: 'Ana', value: 5 },
      { label: 'Lee', value: 9 },
    ])
  })
})
