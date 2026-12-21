import { api, apiRequest, saveDownload } from '@/api/client'

/**
 * Documents of a matter, and document automation.
 *
 * A version is never changed: a new upload, a generation or a restore adds
 * the next one. Approval is of one exact version, named by its SHA-256, and
 * never by the person who made it. Files are downloaded with the bearer
 * token and saved, never opened inline.
 */

// ---- shared ------------------------------------------------------------------------

export type DocumentKind =
  'draft' | 'executed' | 'received' | 'correspondence' | 'evidence' | 'other'
export const DOCUMENT_KINDS: DocumentKind[] = [
  'draft',
  'executed',
  'received',
  'correspondence',
  'evidence',
  'other',
]
export type DocumentStatus = 'active' | 'final' | 'archived'
export const DOCUMENT_STATUSES: DocumentStatus[] = ['active', 'final', 'archived']
export type ScanStatus = 'pending' | 'clean' | 'infected' | 'not_scanned' | 'failed'

/** What the upload form accepts; the server checks again, by the bytes. */
export const ACCEPTED_FILES = '.pdf,.docx,.xlsx,.pptx,.png,.jpg,.jpeg,.txt,.csv'

/** snake_case and single words as a label: "not_scanned" -> "Not scanned". */
export function labelOf(value: string): string {
  const spaced = value.replace(/_/g, ' ')
  return spaced.charAt(0).toUpperCase() + spaced.slice(1)
}

/** 1536 -> "1.5 KB". */
export function sizeOf(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`
}

/** The scan result as a tag: what it says, and how worried to look. */
export function scanBadge(status: ScanStatus): { label: string; severity: string } {
  switch (status) {
    case 'clean':
      return { label: 'Scanned clean', severity: 'success' }
    case 'infected':
      return { label: 'Failed malware scan', severity: 'danger' }
    case 'failed':
      return { label: 'Scan failed', severity: 'warn' }
    case 'pending':
      return { label: 'Scan pending', severity: 'info' }
    default:
      return { label: 'Not scanned', severity: 'secondary' }
  }
}

/** Stored while the scanner was missing or down: may be scanned again. Never an infected file. */
export const isWaitingScan = (status: ScanStatus): boolean =>
  status === 'not_scanned' || status === 'failed'

/** Scan a version file again. Answers its new scan result. */
export const rescanFile = async (fileId: number) =>
  (
    await api.post<{ scanStatus: ScanStatus; scanDetail: string; scannedAt: string }>(
      `/document-files/${fileId}/rescan`,
      {},
    )
  ).data

/** The first 12 characters of a hash, which is what a person compares. */
export const shortHash = (sha: string): string => sha.slice(0, 12)

// ---- documents ---------------------------------------------------------------------

export interface VersionFile {
  id: number
  role: 'original' | 'pdf'
  originalName: string
  sizeBytes: number
  mimeType: string
  extension: string
  sha256: string
  scanStatus: ScanStatus
  scanDetail: string
}

export interface DocumentVersion {
  id: number
  documentId: number
  versionNumber: number
  source: 'upload' | 'generated' | 'restored'
  restoredFromVersionId: number | ''
  note: string
  sha256: string
  createdByUserId: number | ''
  createdByName: string
  approvedAt: string
  approvedByUserId: number | ''
  approvedByName: string
  approvedSha256: string
  approvalNote: string
  files: VersionFile[]
  generationRunId: number | ''
  createdAt: string
  version: number
}

export interface VersionSummary {
  id: number
  versionNumber: number
  source: string
  createdAt: string
  createdByName: string
  approved: boolean
  approvedAt?: string
  approvedByName?: string
  sha256?: string
}

export interface LegalDocument {
  id: number
  matterId: number
  title: string
  kind: DocumentKind
  category: string
  status: DocumentStatus
  description: string
  relatedDocumentId: number | ''
  latestVersionNumber: number
  createdByName: string
  createdAt: string
  updatedAt: string
  version: number
  /** In a list. */
  latestVersion?: VersionSummary | Record<string, never>
  approvedVersion: VersionSummary | Record<string, never>
  /** On one document: newest first. */
  versions?: DocumentVersion[]
  relatedDocument?:
    { id: number; title: string; kind: string; matterId: number } | Record<string, never>
}

export const listDocuments = async (matterId: number) =>
  (await api.get<LegalDocument[]>(`/documents?matterId=${matterId}`)).data

export const getDocument = async (id: number) =>
  (await api.get<LegalDocument>(`/documents/${id}`)).data

export interface NewDocument {
  matterId: number
  title: string
  kind?: DocumentKind
  category?: string
  description?: string
  note?: string
}

export async function uploadDocument(input: NewDocument, file: File): Promise<LegalDocument> {
  const form = new FormData()
  for (const [key, value] of Object.entries(input)) {
    if (value !== undefined && value !== '') form.append(key, String(value))
  }
  form.append('file', file)
  return (await api.upload<LegalDocument>('/documents', form)).data
}

export async function uploadVersion(id: number, file: File, note = ''): Promise<LegalDocument> {
  const form = new FormData()
  if (note) form.append('note', note)
  form.append('file', file)
  return (await api.upload<LegalDocument>(`/documents/${id}/upload`, form)).data
}

// ---- signed engagement letters -----------------------------------------------------------

/** The exact document version behind a client's acceptance of an engagement. */
export interface EngagementDocument {
  id: number
  acceptanceId: number
  documentId: number
  versionNumber: number
  title: string
  attachedByName: string
}

export const listEvidence = async (matterId: number) =>
  (await api.get<EngagementDocument[]>(`/engagement-documents?matterId=${matterId}`)).data
export const attachEvidence = async (acceptanceId: number, documentId: number) =>
  (await api.post<EngagementDocument>('/engagement-documents', { acceptanceId, documentId })).data
export const detachEvidence = async (id: number) => {
  await api.delete<null>(`/engagement-documents/${id}`)
}

export type DocumentChanges = Partial<
  Pick<LegalDocument, 'title' | 'kind' | 'category' | 'description' | 'status'>
> & { version?: number; relatedDocumentId?: number | '' }

export const updateDocument = async (id: number, changes: DocumentChanges) =>
  (await api.patch<LegalDocument>(`/documents/${id}`, changes)).data

export const restoreVersion = async (id: number, versionId: number, note = '') =>
  (await api.post<LegalDocument>(`/documents/${id}/restore`, { versionId, note })).data

export const approveVersion = async (id: number, versionId: number, sha256: string, note = '') =>
  (await api.post<LegalDocument>(`/documents/${id}/approve`, { versionId, sha256, note })).data

/** Download a file and hand it to the browser to save. */
export const saveFile = (fileId: number) => saveDownload(`/document-files/${fileId}`)

/**
 * May this user approve this version? Never their own, never twice, and only
 * with the permission. The server checks all of it again.
 */
export function canApprove(
  version: Pick<DocumentVersion, 'approvedAt' | 'createdByUserId'>,
  userId: number,
  can: (permission: string) => boolean,
): boolean {
  return (
    can('documents.approve') &&
    !version.approvedAt &&
    version.createdByUserId !== '' &&
    version.createdByUserId !== userId
  )
}

/** The file to show first for a version: its PDF if it has one, else the original. */
export function readableFile(version: Pick<DocumentVersion, 'files'>): VersionFile | undefined {
  return (
    version.files.find((f) => f.role === 'pdf') ?? version.files.find((f) => f.role === 'original')
  )
}

// ---- templates and clauses ---------------------------------------------------------

export type TextStatus = 'draft' | 'approved' | 'retired'

export interface TextVersion {
  id: number
  versionNumber: number
  status: TextStatus
  body: string
  bodySha256: string
  changeNote: string
  createdByName: string
  approvedAt: string
  approvedByName: string
  createdAt: string
  version: number
}

export interface DocumentTemplate {
  id: number
  name: string
  category: string
  description: string
  documentKind: DocumentKind
  isActive: boolean
  latestVersionNumber: number
  approvedVersionNumber: number | ''
  hasDraft?: boolean
  /** In a list: the records its approved text is filled from, such as `will`. */
  sources?: string[]
  versions?: TextVersion[]
  version: number
}

export interface Clause {
  id: number
  clauseKey: string
  name: string
  category: string
  isActive: boolean
  latestVersionNumber: number
  approvedVersionNumber: number | ''
  hasDraft?: boolean
  versions?: TextVersion[]
  version: number
}

export interface FieldCatalogue {
  text: Record<string, string>
  flags: Record<string, string>
  lists: Record<string, { label: string; items: string[] }>
  inputPattern: string
}

export async function listTemplates(activeOnly = false) {
  const found = await api.get<DocumentTemplate[]>(
    `/document-templates${activeOnly ? '?active=true' : ''}`,
  )
  return { templates: found.data, fields: found.meta.fields as FieldCatalogue | undefined }
}

export const getTemplate = async (id: number) =>
  (await api.get<DocumentTemplate>(`/document-templates/${id}`)).data

export interface NewTemplate {
  name: string
  body: string
  category?: string
  description?: string
  documentKind?: DocumentKind
  changeNote?: string
}

export const createTemplate = async (input: NewTemplate) =>
  (await api.post<DocumentTemplate>('/document-templates', input)).data

export const updateTemplate = async (
  id: number,
  changes: Partial<
    Pick<DocumentTemplate, 'name' | 'category' | 'description' | 'documentKind' | 'isActive'>
  > & {
    version?: number
  },
) => (await api.patch<DocumentTemplate>(`/document-templates/${id}`, changes)).data

export interface DraftInput {
  body: string
  changeNote?: string
  draftVersion?: number
}

export const saveTemplateDraft = async (id: number, input: DraftInput) =>
  (await api.post<DocumentTemplate>(`/document-templates/${id}/draft`, input)).data

export const approveTemplateVersion = async (id: number, versionId: number, version?: number) =>
  (await api.post<DocumentTemplate>(`/document-templates/${id}/approve`, { versionId, version }))
    .data

export const listClauses = async () => (await api.get<Clause[]>('/clauses')).data

export const getClause = async (id: number) => (await api.get<Clause>(`/clauses/${id}`)).data

export const createClause = async (input: {
  clauseKey: string
  name: string
  body: string
  category?: string
  changeNote?: string
}) => (await api.post<Clause>('/clauses', input)).data

export const updateClause = async (
  id: number,
  changes: Partial<Pick<Clause, 'name' | 'category' | 'isActive'>> & { version?: number },
) => (await api.patch<Clause>(`/clauses/${id}`, changes)).data

export const saveClauseDraft = async (id: number, input: DraftInput) =>
  (await api.post<Clause>(`/clauses/${id}/draft`, input)).data

export const approveClauseVersion = async (id: number, versionId: number, version?: number) =>
  (await api.post<Clause>(`/clauses/${id}/approve`, { versionId, version })).data

/** The draft being worked on, if there is one. */
export const draftOf = (versions: TextVersion[] = []): TextVersion | undefined =>
  versions.find((v) => v.status === 'draft')

/** The approved text in use, if there is one. */
export const approvedOf = (versions: TextVersion[] = []): TextVersion | undefined =>
  versions.find((v) => v.status === 'approved')

/**
 * The `input.<name>` fields a template's text uses, in the order they first
 * appear, so the generate form can ask for each.
 */
export function inputsUsed(body: string): string[] {
  const found: string[] = []
  for (const match of body.matchAll(/\{\{\s*input\.([a-zA-Z][a-zA-Z0-9]{0,39})\s*\}\}/g)) {
    const name = match[1]
    if (name && !found.includes(name)) found.push(name)
  }
  return found
}

// ---- generation --------------------------------------------------------------------

export interface GenerationRun {
  id: number
  templateVersionId: number
  matterId: number
  documentVersionId: number
  repeatOfRunId: number | ''
  snapshotSha256: string
  outputSha256: string
  createdByName: string
  createdAt: string
  snapshot: {
    templateId: number
    templateVersionId: number
    title: string
    values: Record<string, unknown>
    clauses: Record<string, { clauseVersionId: number; bodySha256: string }>
  }
}

export interface GenerateInput {
  matterId: number
  documentId?: number
  title?: string
  category?: string
  inputs?: Record<string, string>
  note?: string
}

export interface Generated {
  document: LegalDocument
  run: GenerationRun
}

/** What GenerateForm asks for; where the document goes is up to its parent. */
export type GenerateFormInput = Pick<GenerateInput, 'documentId' | 'title' | 'inputs'>

export const generateDocument = async (templateId: number, input: GenerateInput) =>
  (await api.post<Generated>(`/document-templates/${templateId}/generate`, input)).data

export const getRun = async (id: number) =>
  (await api.get<GenerationRun>(`/generation-runs/${id}`)).data

export const regenerate = async (runId: number, note = '') =>
  (
    await apiRequest<{ document: LegalDocument; run: GenerationRun; reproduced: boolean }>(
      `/generation-runs/${runId}/regenerate`,
      { method: 'POST', body: JSON.stringify({ note }) },
    )
  ).data
