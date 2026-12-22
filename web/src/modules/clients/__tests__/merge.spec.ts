import { afterEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import PrimeVue from 'primevue/config'
import ToastService from 'primevue/toastservice'
import ConfirmationService from 'primevue/confirmationservice'
import DuplicatesView from '../views/DuplicatesView.vue'
import MergeView from '../views/MergeView.vue'

const push = vi.fn<(to: unknown) => void>()
const replace = vi.fn<(to: unknown) => void>()
vi.mock('vue-router', () => ({ useRouter: () => ({ push, replace }) }))

const contact = (id: number, more: object = {}) => ({
  id,
  kind: 'individual',
  displayName: 'Jane Twice',
  status: 'active',
  notes: '',
  version: 1,
  client: {},
  individual: { givenNames: 'Jane', familyName: 'Twice', dateOfBirth: '', occupation: '' },
  addresses: [],
  emails: [],
  phones: [],
  aliases: [],
  previousNames: [],
  relationships: [],
  mergedFrom: [],
  ...more,
})

async function show(view: Parameters<typeof mount>[0], data: unknown, props = {}) {
  const fetcher = vi.fn<(path: string) => Promise<Response>>(
    async () => new Response(JSON.stringify({ data })),
  )
  vi.stubGlobal('fetch', fetcher)
  const page = mount(view, {
    props,
    global: {
      plugins: [PrimeVue, ToastService, ConfirmationService],
      stubs: { RouterLink: RouterLinkStub },
    },
  })
  await flushPromises()
  return { page, fetcher }
}

const button = (page: Awaited<ReturnType<typeof show>>['page'], text: string) =>
  page.findAll('button').find((b) => b.text() === text)!

afterEach(() => {
  vi.unstubAllGlobals()
  push.mockClear()
  replace.mockClear()
})

describe('possible duplicates', () => {
  it('suggests keeping the one who is a client', async () => {
    const client = contact(2, { client: { id: 8, clientNumber: 'C-8', status: 'active' } })
    const { page } = await show(DuplicatesView, {
      pairs: [{ reason: 'name', contacts: [contact(1), client] }],
      more: false,
    })

    expect(page.text()).toContain('client C-8')
    await button(page, 'Compare').trigger('click')
    expect(push).toHaveBeenCalledWith({ name: 'contact-merge', query: { keep: 2, gone: 1 } })
  })

  it('says so when there are none', async () => {
    const { page } = await show(DuplicatesView, { pairs: [], more: false })

    expect(page.text()).toContain('No likely duplicates.')
  })
})

describe('merging', () => {
  const plan = (refusals: string[]) => ({
    keep: contact(1),
    gone: contact(2, { client: { id: 8, clientNumber: 'C-8' } }),
    result: {
      ...contact(1),
      individual: { givenNames: 'Jane', familyName: 'Twice', occupation: 'Pilot' },
    },
    refusals,
  })

  it('shows the contact as it would be', async () => {
    const { page, fetcher } = await show(MergeView, plan([]), { keep: 1, gone: 2 })

    expect(fetcher.mock.lastCall![0]).toContain('/contact-merges?keepId=1&goneId=2')
    expect(page.text()).toContain('Afterwards')
    expect(page.text()).toContain('Pilot')
    expect(button(page, 'Merge').attributes('disabled')).toBeUndefined()
  })

  it('will not merge what the API refuses, and says why', async () => {
    const { page } = await show(MergeView, plan(['Their dates of birth differ.']), {
      keep: 1,
      gone: 2,
    })

    expect(page.text()).toContain('Their dates of birth differ.')
    expect(page.text()).not.toContain('Afterwards')
    expect(button(page, 'Merge').attributes('disabled')).toBeDefined()
  })

  it('swaps which one is kept', async () => {
    const { page } = await show(MergeView, plan([]), { keep: 1, gone: 2 })
    await button(page, 'Swap').trigger('click')

    expect(replace).toHaveBeenCalledWith({ name: 'contact-merge', query: { keep: 2, gone: 1 } })
  })

  it('asks for nothing until both are chosen', async () => {
    const { fetcher } = await show(MergeView, {}, { keep: 1, gone: 0 })

    expect(fetcher).not.toHaveBeenCalled()
  })
})
