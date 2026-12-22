import { afterEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import PrimeVue from 'primevue/config'
import ChangeLogView from '../views/ChangeLogView.vue'
import { kindLabel, pageOf, shown, telling, words } from '../changes'

describe('the change log in words', () => {
  it('names fields and kinds plainly', () => {
    expect(words('dueOn')).toBe('Due on')
    expect(words('trust_payment_request')).toBe('Trust payment request')
    expect(kindLabel('matter_access')).toBe('Ethical wall')
    expect(kindLabel('something_new')).toBe('Something new')
  })

  it('leaves out what every save changes', () => {
    expect(telling(['title', 'updatedAt', 'version'])).toEqual(['title'])
  })

  it('shows any value as text', () => {
    expect(shown('')).toBe('–')
    expect(shown(0)).toBe('0')
    expect(shown(false)).toBe('No')
    expect(shown([{ id: 3, email: 'a@example.test', isPrimary: true }])).toBe(
      'Email: a@example.test, Is primary: Yes',
    )
  })

  it('links only to a record with a page', () => {
    expect(pageOf('matter', 7)).toBe('/matters/7')
    expect(pageOf('role', 7)).toBeNull()
    expect(pageOf('matter', 0)).toBeNull()
  })
})

describe('the change log screen', () => {
  afterEach(() => vi.unstubAllGlobals())

  const change = {
    id: 9,
    madeAt: '2026-12-09T13:30:00+00:00',
    userId: 4,
    userName: 'Olivia Owner',
    tokenName: 'Website form',
    action: 'update',
    resourceType: 'matter',
    resourceId: 7,
    title: 'Beta sale',
    changedFields: ['title', 'updatedAt', 'version'],
  }

  async function open(limited = false) {
    const fetcher = vi.fn<(path: string) => Promise<Response>>(async (path) => {
      let body: unknown = {
        data: [change],
        meta: { page: 1, perPage: 25, total: 1, totalPages: 1, hasNext: false },
      }
      if (path.includes('/change-log-choices')) {
        const people = [{ id: 4, name: 'Olivia Owner' }]
        body = { data: { people, types: ['matter'], timezone: 'Australia/Sydney', limited } }
      } else if (path.endsWith('/change-log/9')) {
        body = { data: { ...change, before: { title: 'Beta' }, after: { title: 'Beta sale' } } }
      }
      return new Response(JSON.stringify(body))
    })
    vi.stubGlobal('fetch', fetcher)
    const page = mount(ChangeLogView, {
      attachTo: document.body,
      global: { plugins: [PrimeVue], stubs: { RouterLink: RouterLinkStub } },
    })
    await flushPromises()
    return { page, fetcher }
  }

  it('says who changed what, and when in the firm’s time zone', async () => {
    const { page } = await open()

    // 13:30 UTC on the 9th is the 10th in Sydney.
    expect(page.text()).toContain('10 Dec 2026')
    expect(page.text()).toContain('Olivia Owner')
    expect(page.text()).toContain('through Website form')
    expect(page.text()).toContain('Changed: matter')
    expect(page.text()).not.toContain('ethical wall')
    page.unmount()
  })

  it('says so when a wall leaves entries out', async () => {
    const { page } = await open(true)

    expect(page.text()).toContain('An ethical wall keeps you out')
    page.unmount()
  })

  it('asks again from the first page when a filter changes', async () => {
    const { page, fetcher } = await open()
    await page.find('input[type="date"]').setValue('2026-12-01')
    await flushPromises()

    expect(fetcher.mock.lastCall![0]).toContain('page=1')
    expect(fetcher.mock.lastCall![0]).toContain('from=2026-12-01')
    page.unmount()
  })

  it('opens an entry to its values before and after', async () => {
    const { page } = await open()
    await page
      .findAll('button')
      .find((b) => b.text() === 'Details')!
      .trigger('click')
    await flushPromises()

    const dialog = document.querySelector('.change-dialog')!
    expect(dialog.textContent).toContain('Title')
    expect(dialog.textContent).toContain('Beta sale')
    expect(dialog.textContent).toContain('Open the record')
    page.unmount()
  })
})
