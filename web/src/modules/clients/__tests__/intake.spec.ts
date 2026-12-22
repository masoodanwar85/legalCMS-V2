import { describe, expect, it } from 'vitest'
import {
  blankParty,
  currentCheck,
  labelOfReason,
  lastFour,
  mayBeClients,
  matchesByParty,
  nameOfParty,
  nextStep,
  partyFor,
  withCurrentLinks,
  type ConflictCheck,
  type ConflictMatch,
  type Enquiry,
  type Party,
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

describe('returning clients', () => {
  const party = (id: number, overrides: Partial<Party> = {}): Party => ({
    ...blankParty(),
    id,
    givenNames: 'Alex',
    familyName: 'Sample',
    label: 'Alex Sample',
    ...overrides,
  })
  const found = (parties: Party[], matches: ConflictMatch[]) => ({
    parties,
    conflictChecks: [check({ matches })],
  })

  it('asks about a prospective client who looks like someone in the records', () => {
    const asked = mayBeClients(found([party(1)], [match('Alex Sample', 'name', 1)]))
    expect(asked.map((p) => p.id)).toEqual([1])
  })

  it('stops asking once linked', () => {
    const linked = party(1, { contactId: 7 })
    expect(mayBeClients(found([linked], [match('Alex Sample', 'name', 1)]))).toEqual([])
  })

  it('does not ask about other parties, weak likenesses or other enquiries', () => {
    const other = { ...match('Alex Sample', 'name', 1), partyRole: 'other_party' as const }
    const elsewhere = { ...match('Alex Sample', 'enquiry_party', 1), contactId: '' as const }
    expect(mayBeClients(found([party(1, { role: 'other_party' })], [other]))).toEqual([])
    expect(mayBeClients(found([party(1)], [match('Alex Sample', 'similar_name', 1)]))).toEqual([])
    expect(mayBeClients(found([party(1)], [match('Alex Sample', 'related', 1)]))).toEqual([])
    expect(mayBeClients(found([party(1)], [elsewhere]))).toEqual([])
  })

  it('finds the party a match can be linked to', () => {
    const parties = [party(1), party(2)]
    expect(partyFor(parties, match('Alex Sample', 'similar_name', 1))?.id).toBe(1)
    expect(partyFor(parties, match('Alex Sample', 'related', 1))).toBeNull()
    expect(partyFor(parties, match('Bo', 'name', 1))).toBeNull()
  })

  it('prefers the party already linked, then one not yet linked', () => {
    const name = match('Alex Sample', 'name', 1)
    expect(partyFor([party(1), party(2, { contactId: 7 })], name)?.id).toBe(2)
    expect(partyFor([party(1, { contactId: 9 }), party(2)], name)?.id).toBe(2)
  })

  it('drops a link when the party is retyped as someone else, not when a phone is fixed', () => {
    const saved = [party(1, { contactId: 7 })]
    expect(withCurrentLinks([{ ...saved[0]!, phone: '0400 000 009' }], saved)[0]?.contactId).toBe(7)
    expect(withCurrentLinks([{ ...saved[0]!, givenNames: 'Bo' }], saved)[0]?.contactId).toBe('')
    expect(withCurrentLinks([{ ...saved[0]!, role: 'other_party' }], saved)[0]?.contactId).toBe('')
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
