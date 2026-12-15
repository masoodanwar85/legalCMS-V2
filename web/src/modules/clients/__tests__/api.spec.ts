import { describe, expect, it } from 'vitest'
import { describeRelationship, labelOfRelationship, type Relationship } from '../api'

const rel: Relationship = {
  id: 1,
  contactId: 10,
  contactName: 'Alex Sample',
  relatedContactId: 20,
  relatedContactName: 'Example Pty Ltd',
  relationship: 'director',
  description: '',
}

describe('relationships', () => {
  it('reads from the subject side', () => {
    expect(describeRelationship(rel, 10)).toBe('Director of Example Pty Ltd')
  })

  it('reads from the other side', () => {
    expect(describeRelationship(rel, 20)).toBe('Alex Sample is director')
  })

  it('uses the description for other', () => {
    expect(
      describeRelationship({ ...rel, relationship: 'other', description: 'Neighbour' }, 10),
    ).toBe('Neighbour of Example Pty Ltd')
  })

  it('labels multi-word values', () => {
    expect(labelOfRelationship('domestic_partner')).toBe('Domestic partner')
  })
})
