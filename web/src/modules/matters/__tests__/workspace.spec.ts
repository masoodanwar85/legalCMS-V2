import { beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import PrimeVue from 'primevue/config'
import ToastService from 'primevue/toastservice'
import { useAuthStore } from '@/stores/auth'
import OverviewPanel from '../components/OverviewPanel.vue'
import DetailsPanel from '../components/DetailsPanel.vue'
import PeoplePanel from '../components/PeoplePanel.vue'
import { matterTabs } from '../tabs'
import type { Matter } from '../api'

type Answer = { data: unknown; meta?: unknown }
const get = vi.fn<(path: string) => Promise<Answer>>()
const patch = vi.fn<(path: string, body: unknown) => Promise<Answer>>()
vi.mock('@/api/client', async (original) => ({
  ...(await original<typeof import('@/api/client')>()),
  api: {
    get: (path: string) => get(path),
    patch: (path: string, body: unknown) => patch(path, body),
    put: (path: string, body: unknown) => patch(path, body),
  },
}))

const matter = {
  id: 4,
  matterNumber: 'M00004',
  title: 'Wren v Example',
  description: '',
  status: 'open',
  stageId: '',
  matterTypeId: '',
  matterGroupId: '',
  typeName: 'Contract dispute',
  stageName: '',
  groupName: '',
  openedOn: '2026-07-21',
  closedOn: '',
  version: 3,
  clients: [
    { id: 1, clientId: 1, clientNumber: 'C1', contactId: 1, name: 'Wren', isPrimary: true },
  ],
  team: [{ id: 2, staffId: 2, name: 'Avery Assigned', role: 'responsible' }],
  participants: [],
  customFields: [],
} as unknown as Matter

const task = (id: number, title: string, dueOn: string) => ({
  id,
  title,
  dueOn,
  assignments: [],
  dueState: 'none',
})

function open(component: object, permissions: string[]) {
  setActivePinia(createPinia())
  useAuthStore().permissions = permissions
  return mount(component, {
    props: { matter },
    global: { plugins: [PrimeVue, ToastService], stubs: { RouterLink: RouterLinkStub } },
  })
}

// jsdom has none, and a growing text box asks for one.
vi.stubGlobal(
  'ResizeObserver',
  class {
    observe() {}
    unobserve() {}
    disconnect() {}
  },
)

beforeEach(() => {
  get.mockReset().mockRejectedValue(new Error('Unexpected request'))
  patch.mockReset().mockResolvedValue({ data: matter })
})

describe("the matter's tabs", () => {
  it('leaves out those the user has nothing to see on', () => {
    expect(matterTabs(() => true)).toHaveLength(8)
    expect(matterTabs(() => false).map((t) => t.value)).toEqual([
      'overview',
      'emails',
      'file',
      'history',
    ])
    expect(matterTabs((p) => p === 'trust.view').map((t) => t.value)).toContain('money')
  })
})

describe('the overview', () => {
  it('shows the soonest dates whatever order the tasks come in', async () => {
    get.mockImplementation(async (path) => {
      if (path.startsWith('/tasks'))
        return {
          data: [
            task(1, 'No date', ''),
            ...[2, 3, 4, 5, 6].map((n) => task(n, `Later ${n}`, `2027-02-0${n}`)),
            task(7, 'Overdue one', '2026-12-01'),
          ],
          meta: { total: 7 },
        }
      return {
        data: [{ id: 1, title: 'File defence', dueOn: '2026-12-30', dueTime: '', status: 'open' }],
        meta: { total: 1 },
      }
    })
    const view = open(OverviewPanel, ['tasks.view', 'calendar.view'])
    await flushPromises()
    const titles = view.findAll('.title').map((t) => t.text())
    expect(titles).toEqual(['Overdue one', 'File defence', 'Later 2', 'Later 3', 'Later 4'])
    expect(view.text()).toContain('and 3 more')
  })

  it('asks for nothing the user may not see', async () => {
    const view = open(OverviewPanel, [])
    await flushPromises()
    expect(get).not.toHaveBeenCalled()
    expect(view.text()).not.toContain('Money')
    expect(view.text()).toContain('Avery Assigned')
  })
})

describe('forms on the matter', () => {
  it('shows details as text until Edit, and saves against the version read', async () => {
    const view = open(DetailsPanel, ['matters.manage'])
    expect(view.find('input').exists()).toBe(false)

    await view.get('button').trigger('click')
    await flushPromises()
    await view.get('input').setValue('Wren v Example Pty Ltd')
    // Read again elsewhere while the form is open: what was typed stays.
    await view.setProps({ matter: { ...matter, version: 4 } } as never)
    expect((view.get('input').element as HTMLInputElement).value).toBe('Wren v Example Pty Ltd')

    await view.get('form').trigger('submit')
    await flushPromises()
    expect(patch.mock.calls[0]?.[1]).toMatchObject({ title: 'Wren v Example Pty Ltd', version: 3 })
    expect(view.emitted('changed')).toHaveLength(1)
    expect(view.find('form').exists()).toBe(false)
  })

  it('offers no way to change anything without permission', () => {
    expect(open(DetailsPanel, []).find('button').exists()).toBe(false)
    expect(open(PeoplePanel, []).find('button').exists()).toBe(false)
  })
})
