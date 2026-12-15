import { describe, expect, it } from 'vitest'
import {
  blankParty,
  currentCheck,
  labelOfReason,
  lastFour,
  matchesByParty,
  nameOfParty,
  nextStep,
  type ConflictCheck,
  type ConflictMatch,
  type Enquiry,
} from '../intake'

const match = (partyLabel: string, reason: string, id: number): ConflictMatch => ({
  id,
  partyLabel,
  partyRole: 'prospective_client',
  reason,
  matchedName: 'Sam Sample',
  detail: '',
  contactId: 7,
  clientNumber: '',
  clientStatus: '',
  enquiryId: '',
})

const check = (overrides: Partial<ConflictCheck> = {}): ConflictCheck => ({
  id: 1,
  enquiryId: 1,
  status: 'awaiting_decision',
  matchCount: 0,
  runBy: 'Clerk',
  runAt: '2026-12-01T10:00:00',
  version: 1,
  matches: [],
  decisions: [],
  consents: [],
  ...overrides,
})

type Flow = Pick<Enquiry, 'status' | 'conflictChecks' | 'clearance'>
const flow = (overrides: Partial<Flow> = {}): Flow => ({
  status: 'open',
  conflictChecks: [],
  clearance: {
    cleared: false,
    reason: 'Run a conflict check on the current parties first.',
    checkId: '',
    outcome: '',
  },
  ...overrides,
})

describe('parties', () => {
  it('names a person and an organisation', () => {
    expect(nameOfParty({ ...blankParty(), givenNames: 'Alex', familyName: 'Sample' })).toBe(
      'Alex Sample',
    )
    expect(
      nameOfParty({ ...blankParty(), kind: 'organisation', organisationName: 'Example Pty Ltd' }),
    ).toBe('Example Pty Ltd')
  })
})

describe('conflict checks', () => {
  it('ignores superseded checks', () => {
    const old = check({ id: 2, status: 'superseded' })
    expect(currentCheck({ conflictChecks: [old] })).toBeNull()
    expect(currentCheck({ conflictChecks: [old, check({ id: 1 })] })?.id).toBe(1)
  })

  it('groups matches by party, in order', () => {
    const groups = matchesByParty(
      check({
        matches: [match('Alex', 'name', 1), match('Bo', 'phone', 2), match('Alex', 'email', 3)],
      }),
    )
    expect(groups.map((g) => g.party)).toEqual(['Alex', 'Bo'])
    expect(groups[0]?.matches.map((m) => m.id)).toEqual([1, 3])
  })

  it('labels reasons', () => {
    expect(labelOfReason('enquiry_party')).toBe('In another enquiry')
    expect(labelOfReason('something_new')).toBe('Something new')
  })
})

describe('next step', () => {
  it('asks for a check, then a decision, then follows the clearance', () => {
    expect(nextStep(flow())).toBe('Run a conflict check on the parties.')
    expect(nextStep(flow({ conflictChecks: [check()] }))).toContain('lawyer')

    const decided = check({
      status: 'decided',
      decisions: [
        { id: 1, outcome: 'act_with_consent', reasons: 'x', decidedBy: 'O', decidedAt: '' },
      ],
    })
    const waiting = 'The firm may act only with consent, and none has been recorded.'
    expect(
      nextStep(
        flow({
          conflictChecks: [decided],
          clearance: { cleared: false, reason: waiting, checkId: 1, outcome: 'act_with_consent' },
        }),
      ),
    ).toBe(waiting)
    expect(
      nextStep(
        flow({
          conflictChecks: [decided],
          clearance: { cleared: true, reason: '', checkId: 1, outcome: 'act_with_consent' },
        }),
      ),
    ).toContain('accepted')
  })

  it('describes closed enquiries', () => {
    expect(nextStep(flow({ status: 'converted' }))).toContain('Converted')
    expect(nextStep(flow({ status: 'declined' }))).toBe('Closed (declined).')
  })
})

describe('document numbers', () => {
  it('keeps only the last four characters', () => {
    expect(lastFour('PA 000-4321')).toBe('4321')
    expect(lastFour('12')).toBe('12')
    expect(lastFour('')).toBe('')
  })
})
