import { labelOf } from '@/modules/billing/api'
import { sydneyToday } from '@/modules/trust/api'
import {
  CUSTODY_KINDS,
  commandPart,
  createPart,
  updatePart,
  type CustodyRecord,
  type WillSummary,
} from './api'
import { choicesOf, willLabel, type Field, type FormSpec } from './forms'

/** The forms of the safe custody register, used from the register and from a matter. */

const fields: Field[] = [
  { name: 'kind', label: 'Document', kind: 'choice', choices: choicesOf(CUSTODY_KINDS) },
  { name: 'description', label: 'Description' },
  { name: 'ownerName', label: 'Whose it is' },
  { name: 'packetReference', label: 'Packet or envelope number' },
  { name: 'location', label: 'Where it is kept' },
  { name: 'receivedOn', label: 'Received on', kind: 'day' },
  { name: 'receivedFrom', label: 'Received from' },
]

/** @param wills The matter's signed wills, one of which this may be the original of */
export function receiveForm(matterId: number, ownerName: string, wills: WillSummary[]): FormSpec {
  return {
    title: 'Take a document into safe custody',
    fields: wills.length
      ? [
          ...fields,
          {
            name: 'willId',
            label: 'The original of',
            kind: 'choice',
            choices: [
              { label: 'None of the wills here', value: 0 },
              ...wills.map((w) => ({ label: willLabel(w), value: w.id })),
            ],
          },
        ]
      : fields,
    values: { kind: 'will', ownerName, receivedOn: sydneyToday() },
    submitLabel: 'Take into custody',
    save: (input) => createPart('custody-records', { ...input, matterId }),
  }
}

export const editForm = (record: CustodyRecord): FormSpec => ({
  title: `Change: ${record.description}`,
  fields,
  values: { ...record },
  submitLabel: 'Save',
  save: (input) => updatePart('custody-records', record.id, { ...input, version: record.version }),
})

export const releaseForm = (record: CustodyRecord): FormSpec => ({
  title: `Release: ${record.description}`,
  intro: `${labelOf(record.kind)} of ${record.ownerName}, kept at ${record.location}. A release cannot be undone; if it comes back, record it as a new document.`,
  fields: [
    { name: 'releasedOn', label: 'Released on', kind: 'day' },
    { name: 'releasedTo', label: 'Released to' },
    {
      name: 'releaseAuthority',
      label: 'On whose authority',
      kind: 'long',
      hint: 'For example: the owner’s signed request, seen with photo identification.',
    },
  ],
  values: { releasedOn: sydneyToday() },
  submitLabel: 'Release',
  save: (input) =>
    commandPart('custody-records', record.id, 'release', { ...input, version: record.version }),
})
