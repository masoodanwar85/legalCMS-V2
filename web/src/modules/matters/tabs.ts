/** The tabs of a matter's page. */
export type MatterTab =
  'overview' | 'tasks' | 'court' | 'emails' | 'documents' | 'money' | 'file' | 'history'

interface TabInfo {
  value: MatterTab
  label: string
  /** Shown to someone with any of these. None: everyone who can see the matter. */
  anyOf?: string[]
}

const TABS: TabInfo[] = [
  { value: 'overview', label: 'Overview' },
  { value: 'tasks', label: 'Tasks & dates', anyOf: ['tasks.view', 'calendar.view'] },
  { value: 'court', label: 'Court', anyOf: ['proceedings.view'] },
  { value: 'emails', label: 'Emails & notes' },
  { value: 'documents', label: 'Documents', anyOf: ['documents.view'] },
  { value: 'money', label: 'Money', anyOf: ['billing.view', 'trust.view'] },
  { value: 'file', label: 'People & details' },
  { value: 'history', label: 'History' },
]

/** The tabs this user has something to see on. */
export const matterTabs = (can: (permission: string) => boolean): TabInfo[] =>
  TABS.filter((tab) => !tab.anyOf || tab.anyOf.some(can))
