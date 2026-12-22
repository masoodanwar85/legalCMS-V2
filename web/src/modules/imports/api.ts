import { api, saveDownload } from '@/api/client'

/** `running` until the server has saved everything, or nothing. */
export type ImportStatus = 'preview' | 'running' | 'imported' | 'undone'

/**
 * What becomes of a row: a new record, the record that is already here, left
 * out, waiting for the person to choose, or a mistake to correct.
 */
export type RowOutcome = 'create' | 'use' | 'skip' | 'decide' | 'problem'

export type RowChoice = '' | 'skip' | 'same' | 'different'

export interface RowMatch {
  /** `contact:9` is a contact of the firm, `row:14` an earlier row of the file. */
  key: string
  label: string
  reasons: string[]
  /** False when it cannot be the same record: a person and a company, say. */
  canUse: boolean
}

export interface ImportRow {
  row: number
  name: string
  outcome: RowOutcome
  choice: RowChoice
  match: string
  matches: RowMatch[]
  problems: string[]
  notes: string[]
}

export interface ImportCounts {
  contacts: number
  clients: number
  /** Of the clients, how many are former ones. */
  formerClients: number
  matters: number
  /** Rows that are records the firm already has. */
  existing: number
  skipped: number
  problems: number
  undecided: number
}

export interface DataImport {
  id: number
  status: ImportStatus
  originalName: string
  counts: Partial<ImportCounts>
  /** Why the last try saved nothing. */
  error: string
  createdBy: string
  createdAt: string
  importedAt: string
  undoneAt: string
  undoneBy: string
  /** Only while it is a preview. */
  ready?: boolean
  people?: ImportRow[]
  matters?: ImportRow[]
  notes?: string[]
}

export type Sheet = 'people' | 'matters'
export interface Decision {
  choice: RowChoice
  match?: string
}
export type Decisions = Partial<Record<Sheet, Record<string, Decision>>>

export const downloadTemplate = () => saveDownload('/data-import-template')
export const listImports = async () => (await api.get<DataImport[]>('/data-imports')).data
export const getImport = async (id: number) =>
  (await api.get<DataImport>(`/data-imports/${id}`)).data
export const uploadImport = async (file: File) => {
  const form = new FormData()
  form.append('file', file)
  return (await api.upload<DataImport>('/data-imports', form)).data
}
export const decideRows = async (id: number, decisions: Decisions) =>
  (await api.post<DataImport>(`/data-imports/${id}/decide`, decisions)).data
export const runImport = async (id: number, confirmActing: boolean) =>
  (await api.post<DataImport>(`/data-imports/${id}/run`, { confirmActing })).data
export const undoImport = async (id: number) =>
  (await api.post<DataImport>(`/data-imports/${id}/undo`, {})).data
export const discardImport = (id: number) => api.delete(`/data-imports/${id}`)

/* ---- what the screen says ------------------------------------------------ */

export interface ChoiceOption {
  label: string
  value: string
}

/** No choice made. A dropdown shows an empty value as nothing chosen, so it has a name. */
const PLAIN = 'import'

/** A decision as one value for a dropdown: `same|contact:9`, `skip`, ... */
export const choiceValue = (one: Pick<Decision, 'choice' | 'match'>): string =>
  one.choice === 'same' ? `same|${one.match ?? ''}` : one.choice || PLAIN

export function decisionFrom(value: string): Decision {
  if (value === PLAIN) return { choice: '' }
  return value.startsWith('same|')
    ? { choice: 'same', match: value.slice('same|'.length) }
    : { choice: value as RowChoice }
}

/** What someone can choose for a row. */
export function choicesFor(line: ImportRow, sheet: Sheet): ChoiceOption[] {
  const leaveOut = { label: 'Leave this row out', value: 'skip' }
  // A row already left out is sent without its matches: taking that back shows them again.
  if (!line.matches.length) return [{ label: 'Import it', value: PLAIN }, leaveOut]
  if (sheet === 'matters') {
    return [{ label: 'It is another matter, import it', value: 'different' }, leaveOut]
  }
  return [
    ...line.matches
      .filter((m) => m.canUse)
      .map((m) => ({ label: `Same as ${m.label}`, value: `same|${m.key}` })),
    { label: 'Someone else, add them', value: 'different' },
    leaveOut,
  ]
}

export const needsAttention = (line: ImportRow): boolean =>
  line.outcome === 'problem' || line.outcome === 'decide'

export const OUTCOMES: Record<RowOutcome, { label: string; severity: string }> = {
  create: { label: 'Will be added', severity: 'success' },
  use: { label: 'Already here', severity: 'info' },
  skip: { label: 'Left out', severity: 'secondary' },
  decide: { label: 'Your choice', severity: 'warn' },
  problem: { label: 'Mistake', severity: 'danger' },
}

const some = (n: number, one: string, many = `${one}s`) =>
  `${n.toLocaleString('en-AU')} ${n === 1 ? one : many}`

/** "12 contacts, 9 clients (3 former) and 4 matters" */
export function addedLine(counts: Partial<ImportCounts>): string {
  const former = counts.formerClients ? ` (${counts.formerClients} former)` : ''
  const contacts = some(counts.contacts ?? 0, 'contact')
  const clients = some(counts.clients ?? 0, 'client') + former
  return `${contacts}, ${clients} and ${some(counts.matters ?? 0, 'matter')}`
}
