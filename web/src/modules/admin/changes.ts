/** How the change log puts the API's names for things into words. */

const ACTIONS: Record<string, string> = {
  create: 'Added',
  update: 'Changed',
  delete: 'Deleted',
  download: 'Downloaded',
  test: 'Tested',
  merge: 'Merged',
}

/** Kinds whose plain name is not the API's with the underscores taken out. */
const KINDS: Record<string, string> = {
  ai_provider: 'AI provider',
  clause: 'Standard clause',
  contact_verification: 'Identity check',
  custody_record: 'Safe custody record',
  document_service: 'Service of a document',
  estate_journal: 'Estate account entry',
  generation_run: 'Document made from a template',
  matter_access: 'Ethical wall',
  matter_custom_field: 'Matter field',
  matter_relationship: 'Link between matters',
  number_sequence: 'Numbering',
  security_settings: 'Sign-in security',
  stored_file: 'File',
  user_two_step: 'Two-step sign-in',
}

/** Where a kind of record has a page of its own. */
const PAGES: Record<string, (id: number) => string> = {
  matter: (id) => `/matters/${id}`,
  contact: (id) => `/contacts/${id}`,
  invoice: (id) => `/billing/invoices/${id}`,
  estate: (id) => `/estates/${id}`,
}

/** "createdByName" and "created_by_name" both read "Created by name". */
export function words(name: string): string {
  const spaced = name
    .replace(/([a-z0-9])([A-Z])/g, '$1 $2')
    .replace(/_/g, ' ')
    .toLowerCase()
  return spaced.charAt(0).toUpperCase() + spaced.slice(1)
}

export const kindLabel = (type: string) => KINDS[type] ?? words(type)
export const actionLabel = (action: string) => ACTIONS[action] ?? words(action)
export const pageOf = (type: string, id: number) => (id ? (PAGES[type]?.(id) ?? null) : null)

/** Changed by every save, so it says nothing about what someone did. */
const NOISE = new Set(['id', 'version', 'updatedAt', 'createdAt', 'firmId'])
export const telling = (fields: string[]) => fields.filter((field) => !NOISE.has(field))

/** One value from a snapshot, as text someone can compare by eye. */
export function shown(value: unknown): string {
  if (value === undefined || value === null || value === '') return '–'
  if (typeof value === 'boolean') return value ? 'Yes' : 'No'
  if (Array.isArray(value)) {
    return value.length ? value.map((item) => shown(item)).join('\n') : '–'
  }
  if (typeof value === 'object') {
    return Object.entries(value)
      .filter(([key, inner]) => !NOISE.has(key) && shown(inner) !== '–')
      .map(([key, inner]) => `${words(key)}: ${shown(inner).replace(/\n/g, '; ')}`)
      .join(', ')
  }
  return String(value)
}
