import { beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import PrimeVue from 'primevue/config'
import ConfirmationService from 'primevue/confirmationservice'
import { ApiError } from '@/api/client'
import { useAuthStore } from '@/stores/auth'
import ProceedingDetails from '../components/ProceedingDetails.vue'
import ServicePanel from '../components/ServicePanel.vue'
import type { Proceeding } from '../api'

const send = vi.fn<(path: string, body: unknown) => Promise<{ data: unknown }>>()
vi.mock('@/api/client', async (original) => ({
  ...(await original<typeof import('@/api/client')>()),
  api: {
    get: async () => ({ data: [] }),
    post: (path: string, body: unknown) => send(path, body),
    patch: (path: string, body: unknown) => send(path, body),
  },
}))
vi.stubGlobal(
  'ResizeObserver',
  class {
    observe() {}
    unobserve() {}
    disconnect() {}
  },
)

const proceeding = {
  id: 7,
  title: 'Wren v Example',
  courtName: 'Sample Court',
  registry: '',
  division: '',
  fileNumber: 'S1',
  status: 'active',
  commencedOn: '',
  concludedOn: '',
  notes: '',
  version: 3,
  matters: [],
} as unknown as Proceeding

const reload = vi.fn<() => Promise<void>>(async () => {})
function open(component: object, permissions: string[]) {
  setActivePinia(createPinia())
  useAuthStore().permissions = permissions
  return mount(component, {
    props: { proceeding, reload },
    global: { plugins: [PrimeVue, ConfirmationService] },
  })
}

beforeEach(() => {
  reload.mockClear()
  send.mockReset().mockResolvedValue({ data: {} })
})

describe("a proceeding's cards", () => {
  it('are plain text to someone who may not manage them', () => {
    for (const card of [ProceedingDetails, ServicePanel]) {
      expect(open(card, []).find('button, input').exists()).toBe(false)
    }
  })

  it('save the details against the version the form was opened on', async () => {
    const card = open(ProceedingDetails, ['proceedings.manage'])
    await card.get('button').trigger('click')
    await card.setProps({ proceeding: { ...proceeding, version: 4 } } as never)
    await card.get('form').trigger('submit')
    await flushPromises()
    expect(send.mock.calls[0]?.[1]).toMatchObject({ title: 'Wren v Example', version: 3 })
    expect(reload).toHaveBeenCalledOnce()
    expect(card.find('form').exists()).toBe(false)
  })

  it('keep the form open, and say why, when a change is refused', async () => {
    send.mockRejectedValue(new ApiError(422, 'invalid', 'Give a court.', { courtName: 'Needed.' }))
    const card = open(ProceedingDetails, ['proceedings.manage'])
    await card.get('button').trigger('click')
    await card.get('form').trigger('submit')
    await flushPromises()
    expect(card.find('form').exists()).toBe(true)
    expect(card.text()).toContain('Needed.')
    expect(reload).not.toHaveBeenCalled()
  })

  it('record service on someone who is not a contact by the name typed', async () => {
    const card = open(ServicePanel, ['proceedings.manage'])
    await card.get('button').trigger('click')
    await card.get('form input').setValue('Defence')
    card.findComponent({ name: 'AutoComplete' }).vm.$emit('update:modelValue', 'Pat Typed')
    await card.get('form').trigger('submit')
    await flushPromises()
    const body = send.mock.calls[0]?.[1]
    expect(body).toMatchObject({ proceedingId: 7, servedOnName: 'Pat Typed' })
    expect(body).not.toHaveProperty('servedOnId')
  })
})
