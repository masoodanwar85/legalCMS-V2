import { beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import PrimeVue from 'primevue/config'
import { ApiError } from '@/api/client'
import { useAuthStore } from '@/stores/auth'
import DashboardView from '../DashboardView.vue'

const get = vi.fn<(path: string) => Promise<{ data: unknown; meta?: unknown }>>()
vi.mock('@/api/client', async (original) => ({
  ...(await original<typeof import('@/api/client')>()),
  api: { get: (path: string) => get(path) },
}))

const deadline = {
  id: 7,
  title: 'File defence',
  dueOn: '2026-12-01',
  dueTime: '16:00',
  timezone: 'Australia/Sydney',
  matterNumber: 'M-1',
  matterTitle: 'Wren v Example',
  status: 'open',
  dueState: 'overdue',
  verified: false,
}
const hearing = { title: 'Wren v Example', date: '2026-12-30', time: '09:30', proceedingId: 3 }

function answers(path: string): { data: unknown; meta?: unknown } {
  if (path.includes('unassigned=true')) {
    if (path.startsWith('/deadlines'))
      return { data: [{ ...deadline, id: 9, title: 'Orphan deadline' }], meta: { total: 1 } }
    return { data: [{ ...hearing, id: 4, title: 'Orphan hearing', status: 'listed' }] }
  }
  if (path.startsWith('/deadlines')) return { data: [deadline], meta: { total: 8 } }
  if (path.startsWith('/calendar'))
    return {
      data: [
        { ...hearing, id: 1, status: 'listed', detail: 'Local Court' },
        { ...hearing, id: 2, status: 'adjourned', detail: 'Adjourned Court' },
      ],
    }
  if (path.startsWith('/tasks')) return { data: [], meta: { total: 0 } }
  if (path === '/invoice-totals')
    return {
      data: { count: 3, outstanding: '1234.50', overdueCount: 1, overdue: '330.00', today: '' },
    }
  if (path === '/renewals')
    return {
      data: [
        {
          source: 'certificates',
          heading: 'Practising certificates',
          title: 'Avery Assigned: NSW practising certificate',
          when: 'Expired: was valid to Wed 30 Jun 2027',
          context: 'Unrestricted',
          path: '/admin/staff?person=4',
          overdue: true,
        },
      ],
    }
  if (path === '/trust-totals') return { data: { held: '500.00', inDebit: 1, accounts: [] } }
  throw new Error(`Unexpected request: ${path}`)
}

async function open(permissions: string[]) {
  setActivePinia(createPinia())
  useAuthStore().permissions = permissions
  const view = mount(DashboardView, {
    global: { plugins: [PrimeVue], stubs: { RouterLink: RouterLinkStub } },
  })
  await flushPromises()
  return view
}

const ALL = ['calendar.view', 'proceedings.view', 'tasks.view', 'billing.view', 'trust.view']
const asked = () => get.mock.calls.map(([path]) => path.split('?')[0])

describe('the dashboard', () => {
  beforeEach(() => {
    get.mockReset().mockImplementation(async (path) => answers(path))
  })

  it("shows the person's own work and the firm's money", async () => {
    const text = (await open(ALL)).text()

    expect(text).toContain('File defence')
    expect(text).toContain('Overdue')
    expect(text).toContain('Not verified')
    expect(text).toContain('and 7 more')
    expect(text).toContain('No open tasks are assigned to you.')
    expect(text).toContain('$1,234.50')
    expect(text).toContain('$330.00 overdue on 1 invoice')
    expect(text).toContain('$500.00')
    expect(text).toContain('1 ledger is in debit')

    const own = get.mock.calls.map(([path]) => path).filter((p) => p.includes('mine=true'))
    expect(own).toHaveLength(3)
    expect(own.map((path) => path.split('?')[0]).sort()).toEqual([
      '/calendar',
      '/deadlines',
      '/tasks',
    ])
  })

  it('lists what nobody is on, and says so when there is nothing', async () => {
    const text = (await open(ALL)).text()
    expect(text).toContain('Orphan deadline')
    expect(text).toContain('Orphan hearing')

    get.mockImplementation(async (path) =>
      path.includes('unassigned=true') ? { data: [], meta: { total: 0 } } : answers(path),
    )
    const none = (await open(ALL)).text()
    expect(none).toContain('Nothing is waiting for you to assign someone.')
    expect(none).not.toContain('Orphan')
  })

  it('lists the renewals this person is reminded about, each linked to where it is done', async () => {
    const view = await open(['staff.view'])

    expect(asked()).toEqual(['/renewals'])
    expect(view.text()).toContain('Avery Assigned: NSW practising certificate')
    expect(view.text()).toContain('Expired: was valid to Wed 30 Jun 2027 · Unrestricted')
    expect(view.text()).toContain('Overdue')
    expect(view.findAllComponents(RouterLinkStub).map((l) => l.props('to'))).toContain(
      '/admin/staff?person=4',
    )
  })

  it('leaves out hearings that were adjourned', async () => {
    const text = (await open(ALL)).text()

    expect(text).toContain('Local Court')
    expect(text).not.toContain('Adjourned Court')
  })

  it('neither shows nor asks for what the role does not allow', async () => {
    const text = (await open(['calendar.view', 'tasks.view'])).text()

    expect(asked().sort()).toEqual(['/deadlines', '/deadlines', '/tasks'])
    expect(text).not.toContain('My hearings')
    expect(text).not.toContain('Unpaid bills')
    expect(text).not.toContain('Held in trust')
  })

  it('says so when the role allows none of it', async () => {
    const text = (await open(['users.view'])).text()

    expect(text).toContain('Your role has nothing to show here.')
    expect(get).not.toHaveBeenCalled()
  })

  it('shows a failure as a failure, never as nothing due, and leaves the rest alone', async () => {
    get.mockImplementation(async (path) => {
      if (path.startsWith('/tasks')) throw new ApiError(500, 'server_error', 'It broke.')
      return answers(path)
    })
    const view = await open(ALL)

    expect(view.text()).toContain('It broke.')
    expect(view.text()).not.toContain('No open tasks')
    expect(view.text()).toContain('File defence')

    get.mockImplementation(async (path) => answers(path))
    await view
      .findAll('button')
      .find((b) => b.text() === 'Try again')!
      .trigger('click')
    await flushPromises()
    expect(view.text()).toContain('No open tasks are assigned to you.')
  })
})
