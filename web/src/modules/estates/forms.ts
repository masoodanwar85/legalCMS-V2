import { labelOf } from '@/modules/billing/api'
import { listContacts } from '@/modules/clients/api'
import { listMatters } from '@/modules/matters/api'
import { listWills } from './api'

/**
 * The forms of this module, as data. Every part of an estate is a short form
 * in a dialog, so one component (FormDialog) draws them all.
 */

export interface Choice {
  label: string
  value: number | string
}

export interface Field {
  /** What the server calls it. */
  name: string
  label: string
  /** Default `text`. `person` is a contact or a typed name; `pick` must be chosen from a search. */
  kind?: 'text' | 'long' | 'day' | 'money' | 'choice' | 'flag' | 'person' | 'pick'
  choices?: Choice[]
  search?: (q: string) => Promise<Choice[]>
  hint?: string
}

/** What a picker holds: a choice, or the text typed so far. */
export type Picked = Choice | string | null

export interface FormSpec {
  title: string
  /** Said above the fields. With no fields, the question being confirmed. */
  intro?: string
  fields: Field[]
  values?: Record<string, unknown>
  submitLabel: string
  danger?: boolean
  /** `key` is the same for every attempt of one form, for a posting that must happen once. */
  save: (input: Record<string, unknown>, key: string) => Promise<unknown>
}

export const choicesOf = (values: readonly string[]): Choice[] =>
  values.map((value) => ({ label: labelOf(value), value }))

/** How a form starts: what it was given, or empty in the way each kind of field needs. */
export function startValues(spec: FormSpec): Record<string, unknown> {
  return Object.fromEntries(
    spec.fields.map((f) => {
      const given = spec.values?.[f.name]
      if (f.kind === 'flag') return [f.name, given ?? true]
      if (f.kind === 'choice') return [f.name, given || null]
      if (f.kind === 'person') {
        const contactId = spec.values?.contactId
        return [
          f.name,
          contactId && given ? { label: String(given), value: Number(contactId) } : (given ?? ''),
        ]
      }
      return [f.name, given ?? (f.kind === 'pick' ? null : '')]
    }),
  )
}

/**
 * What is sent: a person becomes a name and `contactId` (0 for a typed name),
 * a pick becomes its id (0 for none). Text that was only typed into a pick is
 * not a choice, so it is refused here rather than dropped.
 */
export function readValues(
  fields: Field[],
  values: Record<string, unknown>,
): { input: Record<string, unknown>; errors: Record<string, string> } {
  const input: Record<string, unknown> = {}
  const errors: Record<string, string> = {}
  for (const f of fields) {
    const value = values[f.name]
    const chosen = value !== null && typeof value === 'object' ? (value as Choice) : null
    if (f.kind === 'person') {
      input.contactId = chosen ? chosen.value : 0
      input[f.name] = chosen ? chosen.label : (value ?? '')
    } else if (f.kind === 'pick') {
      if (typeof value === 'string' && value.trim()) errors[f.name] = 'Choose one from the list.'
      input[f.name] = chosen ? chosen.value : 0
    } else {
      input[f.name] = value ?? ''
    }
  }
  return { input, errors }
}

// ---- searches ------------------------------------------------------------------------

export const searchContacts = async (q: string): Promise<Choice[]> =>
  (await listContacts({ q, status: 'active' }, 1, 10)).items.map((c) => ({
    label: c.displayName,
    value: c.id,
  }))
export const searchMatters = async (q: string): Promise<Choice[]> =>
  (await listMatters({ q, status: '' }, 1, 10)).items.map((m) => ({
    label: `${m.matterNumber} ${m.title}`,
    value: m.id,
  }))
export const willLabel = (w: { testatorName: string; kind: string; signedOn: string }) =>
  `${w.testatorName}, ${w.kind}${w.signedOn ? ` signed ${w.signedOn}` : ''}`
export const searchWills = async (q: string): Promise<Choice[]> =>
  (await listWills({ q }, 1, 10)).items.map((w) => ({ label: willLabel(w), value: w.id }))
