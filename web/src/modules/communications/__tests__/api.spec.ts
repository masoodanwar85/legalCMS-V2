import { describe, expect, it } from 'vitest'
import {
  forTimeBox,
  headingOf,
  peopleLine,
  peopleOf,
  personFrom,
  personLabel,
  typedAs,
  type Person,
} from '../api'
import type { MatterClient, Participant } from '@/modules/matters/api'

const person = (role: Person['role'], name: string, address = ''): Person => ({
  role,
  name,
  address,
  contactId: '',
})

describe('headingOf', () => {
  it('says which way an email or call went, and nothing of the kind for a note', () => {
    expect(headingOf({ kind: 'email', direction: 'incoming' })).toBe('Email received')
    expect(headingOf({ kind: 'email', direction: 'outgoing' })).toBe('Email sent')
    expect(headingOf({ kind: 'call', direction: 'incoming' })).toBe('Call received')
    expect(headingOf({ kind: 'call', direction: 'outgoing' })).toBe('Call made')
    expect(headingOf({ kind: 'file_note', direction: '' })).toBe('File note')
  })
})

describe('peopleLine', () => {
  it('reads an email as from whom to whom, and cuts a long list short', () => {
    const people = [
      person('from', 'Ann'),
      person('to', '', 'b@example.test'),
      person('to', 'Cal'),
      person('cc', 'Dee'),
    ]
    expect(peopleLine(people)).toBe('Ann to b@example.test, Cal and 1 more')
  })

  it('names who a call was with', () => {
    expect(peopleLine([person('spoke_with', 'Ann')])).toBe('Ann')
    expect(peopleLine([])).toBe('')
  })
})

describe('personFrom', () => {
  const known = [
    { contactId: 7, name: 'Ann Lee' },
    { contactId: 8, name: 'Sam Roe' },
    { contactId: 9, name: 'Sam Roe' },
  ]

  it('matches one of the matter’s people whatever the capitals', () => {
    expect(personFrom(' ann lee ', 'to', known)).toEqual({
      role: 'to',
      name: 'ann lee',
      address: '',
      contactId: 7,
    })
  })

  it('does not guess between two people of one name', () => {
    expect(personFrom('Sam Roe', 'to', known)?.contactId).toBe('')
  })

  it('takes a name with an address, or an address alone', () => {
    expect(personFrom('"Ann Lee" <ann@example.test>', 'from', known)).toEqual({
      role: 'from',
      name: 'Ann Lee',
      address: 'ann@example.test',
      contactId: 7,
    })
    expect(personFrom('bo@example.test', 'from', known)).toMatchObject({
      name: '',
      address: 'bo@example.test',
    })
  })

  it('is nobody for an empty box', () => {
    expect(personFrom('  ', 'to', known)).toBeNull()
  })

  it('reads back what typedAs writes', () => {
    const one = person('to', 'Ann', 'ann@example.test')
    expect(personFrom(typedAs(one), 'to', [])).toEqual(one)
    expect(personLabel(one)).toBe('Ann (ann@example.test)')
  })
})

describe('peopleOf', () => {
  it('lists each contact once, clients first', () => {
    const clients = [{ contactId: 1, name: 'Ann' }] as MatterClient[]
    const participants = [
      { contactId: 2, name: 'Bo' },
      { contactId: 1, name: 'Ann' },
    ] as Participant[]
    expect(peopleOf({ clients, participants })).toEqual([
      { contactId: 1, name: 'Ann' },
      { contactId: 2, name: 'Bo' },
    ])
  })
})

describe('forTimeBox', () => {
  it('writes the local time to the minute', () => {
    expect(forTimeBox(new Date(2026, 0, 5, 9, 7))).toBe('2026-01-05T09:07')
  })
})
