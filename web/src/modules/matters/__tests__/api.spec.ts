import { describe, expect, it } from 'vitest'
import {
  choicesOf,
  displayValue,
  headlineOf,
  keepingText,
  keyFromLabel,
  labelOf,
  notesAfterReload,
  splitChoices,
  stagesFor,
  type ClosureCheck,
  type Stage,
} from '../api'

const stage = (
  id: number,
  name: string,
  matterTypeId: number | '',
  sortOrder: number,
  isActive = true,
): Stage => ({
  id,
  name,
  matterTypeId,
  sortOrder,
  isActive,
  version: 1,
})

describe('keeping closed files', () => {
  const file = {
    state: 'keeping' as const,
    closedOn: '2020-01-01',
    years: 7,
    keepUntil: '2027-01-01',
    source: 'Example',
  }

  it('says what a hold does without hiding the period', () => {
    expect(keepingText({ ...file, state: 'held' })).toBe(
      'Its records must be kept while the hold lasts. Kept until 2027-01-01.',
    )
  })

  it('never calls a file with no period permanent', () => {
    const unset = { ...file, years: '' as const, keepUntil: '' }
    expect(keepingText({ ...unset, state: 'permanent' })).toBe('Kept permanently.')
    expect(keepingText({ ...unset, state: 'no_period', source: '' })).toBe(
      'No retention period covers this file.',
    )
  })
})

describe('matters helpers', () => {
  it('labels values in plain words', () => {
    expect(labelOf('on_hold')).toBe('On hold')
    expect(labelOf('other_party')).toBe('Other party')
    expect(labelOf('other_party_solicitor')).toBe("Other party's solicitor")
    expect(labelOf('')).toBe('')
  })

  it('heads a matter with its number and title', () => {
    expect(headlineOf({ matterNumber: 'M00012', title: 'Smith purchase' })).toBe(
      'M00012 Smith purchase',
    )
  })

  it('offers the active stages for all matters and for this type, in order', () => {
    const list = [
      stage(1, 'Settlement', 5, 30),
      stage(2, 'Intake', '', 10),
      stage(3, 'Old', '', 5, false),
      stage(4, 'Probate', 6, 20),
      stage(5, 'Exchange', 5, 20),
    ]
    expect(stagesFor(list, 5).map((s) => s.id)).toEqual([2, 5, 1])
    expect(stagesFor(list, '').map((s) => s.id)).toEqual([2])
  })

  it('reads choices from JSON text or a list, and from typed text', () => {
    expect(choicesOf({ choices: '["Buyer","Seller"]' })).toEqual(['Buyer', 'Seller'])
    expect(choicesOf({ choices: ['A'] })).toEqual(['A'])
    expect(choicesOf({ choices: '' })).toEqual([])
    expect(choicesOf({ choices: 'not json' })).toEqual([])
    expect(splitChoices(' Buyer, Seller,,\nBoth ')).toEqual(['Buyer', 'Seller', 'Both'])
  })

  it('shows custom values in words', () => {
    expect(displayValue({ fieldType: 'yes_no', value: 'yes' })).toBe('Yes')
    expect(displayValue({ fieldType: 'yes_no', value: 'no' })).toBe('No')
    expect(displayValue({ fieldType: 'text', value: '' })).toBe('—')
    expect(displayValue({ fieldType: 'number', value: '12' })).toBe('12')
  })

  it('makes a field key the API accepts from a label', () => {
    expect(keyFromLabel('Settlement date')).toBe('settlement_date')
    expect(keyFromLabel('  2nd Vendor (name) ')).toBe('nd_vendor_name')
    expect(keyFromLabel('Title reference #')).toBe('title_reference')
  })

  it('keeps a half-written closing note only while its finding stands', () => {
    const check = (checkKey: string, detail: string, note = ''): ClosureCheck => ({
      checkKey,
      detail,
      note,
      label: checkKey,
      result: 'attention',
      notedByName: '',
    })
    const before = [check('tasks', '1 open'), check('invoices', '1 unpaid'), check('custody', 'x')]
    const fresh = [
      check('tasks', '1 open'),
      check('invoices', '2 unpaid'),
      check('custody', 'x', 'Returned'),
    ]
    const typed = { tasks: 'Not needed', invoices: 'Paid by plan', custody: '' }
    expect(notesAfterReload(before, typed, fresh)).toEqual({
      tasks: 'Not needed',
      invoices: '',
      custody: 'Returned',
    })
    expect(notesAfterReload([], {}, fresh).custody).toBe('Returned')
  })
})
