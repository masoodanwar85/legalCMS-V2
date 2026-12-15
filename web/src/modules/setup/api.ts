import { api } from '@/api/client'

// ---- jurisdictions (shared by every firm, read-only) -------------------------

export interface Jurisdiction {
  id: number
  code: string
  name: string
  kind: 'federal' | 'state' | 'territory'
  sortOrder: number
  isActive: boolean
}

export const listJurisdictions = async () => (await api.get<Jurisdiction[]>('/jurisdictions')).data

// ---- practice areas, matter types, subtypes ----------------------------------

/** What the three classification lists share. */
export interface ClassificationRecord {
  id: number
  name: string
  code: string
  description: string
  isActive: boolean
  version: number
  /** Matter types only. */
  practiceAreaId?: number
  /** Subtypes only. */
  matterTypeId?: number
}

/** The three lists, by the path the API serves them on. */
export type ClassificationKind = 'practice-areas' | 'matter-types' | 'matter-subtypes'

/** The query parameter that narrows each list to one parent. */
export const PARENT_PARAM: Record<ClassificationKind, 'practiceAreaId' | 'matterTypeId' | null> = {
  'practice-areas': null,
  'matter-types': 'practiceAreaId',
  'matter-subtypes': 'matterTypeId',
}

export type ClassificationInput = Partial<Omit<ClassificationRecord, 'id'>>

export async function listClassification(kind: ClassificationKind, parentId?: number) {
  const param = PARENT_PARAM[kind]
  const query = param && parentId ? `?${param}=${encodeURIComponent(parentId)}` : ''
  return (await api.get<ClassificationRecord[]>(`/${kind}${query}`)).data
}
export const createClassification = async (kind: ClassificationKind, input: ClassificationInput) =>
  (await api.post<ClassificationRecord>(`/${kind}`, input)).data
export const updateClassification = async (
  kind: ClassificationKind,
  id: number,
  input: ClassificationInput,
) => (await api.patch<ClassificationRecord>(`/${kind}/${id}`, input)).data
export const deleteClassification = async (kind: ClassificationKind, id: number) => {
  await api.delete<null>(`/${kind}/${id}`)
}

// ---- number sequences --------------------------------------------------------

export interface NumberSequence {
  id: number
  /** "matter" or "client". */
  key: string
  prefix: string
  padding: number
  nextValue: number
  version: number
}

export type NumberSequenceInput = Pick<NumberSequence, 'prefix' | 'padding' | 'nextValue'> & {
  version?: number
}

export const listSequences = async () => (await api.get<NumberSequence[]>('/number-sequences')).data
export const updateSequence = async (id: number, input: NumberSequenceInput) =>
  (await api.patch<NumberSequence>(`/number-sequences/${id}`, input)).data

/**
 * How the next number will look: the prefix, then the value zero-padded.
 * The same rule as SetupService.format() on the server.
 */
export function formatNumber(prefix: string, padding: number, value: number): string {
  return prefix + String(value).padStart(padding, '0')
}
