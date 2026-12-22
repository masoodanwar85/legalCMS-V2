import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import PrimeVue from 'primevue/config'
import ConfirmationService from 'primevue/confirmationservice'
import ToastService from 'primevue/toastservice'
import ImportView from '../views/ImportView.vue'
import {
  addedLine,
  choiceValue,
  choicesFor,
  decisionFrom,
  type DataImport,
  type ImportRow,
} from '../api'

const line = (over: Partial<ImportRow> = {}): ImportRow => ({
  row: 2,
  name: 'Jane Citizen',
  outcome: 'create',
  choice: '',
  match: '',
  matches: [],
  problems: [],
  notes: [],
  ...over,
})
const match = { key: 'contact:9', label: 'Jane Citizen (contact)', reasons: ['same name'] }

describe('choices for a row', () => {
  it('offers the likely records, but never one of another kind', () => {
    const two = line({
      matches: [
        { ...match, canUse: true },
        { ...match, key: 'contact:10', label: 'Jane Citizen Pty Ltd (contact)', canUse: false },
      ],
    })
    expect(choicesFor(two, 'people').map((o) => o.value)).toEqual([
      'same|contact:9',
      'different',
      'skip',
    ])
    expect(choicesFor(two, 'matters').map((o) => o.value)).toEqual(['different', 'skip'])
    expect(choicesFor(line(), 'people').map((o) => o.value)).toEqual(['import', 'skip'])
  })

  it('turns into a decision and back', () => {
    for (const value of ['import', 'skip', 'different', 'same|row:14']) {
      expect(choiceValue(decisionFrom(value))).toBe(value)
    }
    expect(decisionFrom('import')).toEqual({ choice: '' })
  })
})

describe('what was added', () => {
  it('reads as a sentence', () => {
    expect(addedLine({ contacts: 1200, clients: 9, formerClients: 3, matters: 1 })).toBe(
      '1,200 contacts, 9 clients (3 former) and 1 matter',
    )
    expect(addedLine({})).toBe('0 contacts, 0 clients and 0 matters')
  })
})

describe('the import page', () => {
  const answers = new Map<string, unknown>()
  const calls: { method: string; path: string; body: unknown }[] = []
  let page: ReturnType<typeof mount> | undefined

  const one = (over: Partial<DataImport> = {}): DataImport => ({
    id: 5,
    status: 'preview',
    originalName: 'old.xlsx',
    counts: { contacts: 1, clients: 1, matters: 1, problems: 0, undecided: 0 },
    error: '',
    createdBy: 'Olivia',
    createdAt: '',
    importedAt: '',
    undoneAt: '',
    undoneBy: '',
    ready: true,
    people: [line()],
    matters: [line({ name: 'Her will' })],
    notes: [],
    ...over,
  })

  async function open(preview: DataImport) {
    answers.set('GET /data-imports', [preview])
    answers.set('GET /data-imports/5', preview)
    page = mount(ImportView, { global: { plugins: [PrimeVue, ConfirmationService, ToastService] } })
    await flushPromises()
    return page
  }
  const button = (label: string) => page!.findAll('button').find((b) => b.text().includes(label))

  beforeEach(() => {
    answers.clear()
    calls.length = 0
    vi.stubGlobal('matchMedia', () => ({
      matches: false,
      addEventListener: () => {},
      removeEventListener: () => {},
    }))
    vi.stubGlobal('fetch', async (url: string, init: RequestInit = {}) => {
      const method = init.method ?? 'GET'
      const path = url.replace(/^.*\/api\/v1/, '')
      calls.push({ method, path, body: init.body ? JSON.parse(String(init.body)) : null })
      return new Response(JSON.stringify({ data: answers.get(`${method} ${path}`) ?? {} }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      })
    })
  })
  afterEach(() => {
    page?.unmount()
    page = undefined
    vi.unstubAllGlobals()
  })

  it('imports matters only after the firm says it already acts on them', async () => {
    await open(one())
    expect(page!.text()).toContain('Deadlines are not imported')
    expect(button('Import')!.attributes('disabled')).toBeDefined()

    await page!.find('#i-acting').setValue(true)
    answers.set('POST /data-imports/5/run', one({ status: 'running' }))
    await page!.findAll('.finish button')[0]!.trigger('click')
    await flushPromises()

    expect(calls.at(-1)).toMatchObject({
      path: '/data-imports/5/run',
      body: { confirmActing: true },
    })
    expect(page!.text()).toContain('You can leave this page')
  })

  it('shows only what needs a person, and leaves out the mistakes in one go', async () => {
    await open(
      one({
        ready: false,
        counts: { contacts: 1, clients: 1, matters: 1, problems: 1, undecided: 0 },
        people: [
          line({ name: 'Fine Person' }),
          line({ row: 3, name: 'Bad Row', outcome: 'problem', problems: ['Type: use Person'] }),
        ],
      }),
    )
    expect(page!.text()).toContain('Type: use Person')
    expect(page!.text()).not.toContain('Fine Person')
    expect(page!.find('#i-acting').exists()).toBe(false)

    answers.set('POST /data-imports/5/decide', one())
    await button('Leave out every row')!.trigger('click')
    await flushPromises()

    expect(calls.at(-1)!.body).toEqual({ people: { '3': { choice: 'skip' } }, matters: {} })
    expect(page!.find('#i-acting').exists()).toBe(true)
  })
})
