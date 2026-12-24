import { beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import PrimeVue from 'primevue/config'
import { useAuthStore } from '@/stores/auth'
import ContactDetails from '../components/ContactDetails.vue'
import ContactForm from '../components/ContactForm.vue'
import type { Contact } from '../api'

const patch = vi.fn<(path: string, body: unknown) => Promise<{ data: unknown }>>()
vi.mock('@/api/client', async (original) => ({
  ...(await original<typeof import('@/api/client')>()),
  api: { patch: (path: string, body: unknown) => patch(path, body) },
}))
vi.stubGlobal(
  'ResizeObserver',
  class {
    observe() {}
    unobserve() {}
    disconnect() {}
  },
)

const contact = {
  id: 5,
  kind: 'individual',
  displayName: 'Robin Wren',
  status: 'active',
  notes: '',
  version: 2,
  individual: { givenNames: 'Robin', familyName: 'Wren', occupation: '' },
  addresses: [],
  emails: [{ kind: 'work', email: 'robin@example.invalid', isPrimary: true }],
  phones: [],
  aliases: [],
  previousNames: ['Robin Finch'],
  mergedFrom: [],
  relationships: [],
  client: {},
} as unknown as Contact

function open(component: object, permissions: string[]) {
  setActivePinia(createPinia())
  useAuthStore().permissions = permissions
  return mount(component, { props: { contact }, global: { plugins: [PrimeVue] } })
}

beforeEach(() => patch.mockReset().mockResolvedValue({ data: contact }))

describe('a contact', () => {
  it('is read as text, leaving out what is blank', () => {
    const page = open(ContactDetails, [])
    expect(page.text()).toContain('Robin Finch')
    expect(page.text()).toContain('robin@example.invalid')
    expect(page.text()).not.toContain('Occupation')
    expect(page.find('button, input').exists()).toBe(false)
  })

  it('keeps what was typed, and its version, when read again behind the form', async () => {
    const form = open(ContactForm, ['contacts.manage'])
    await form.get('#ind-familyName').setValue('Heron')
    await form.setProps({ contact: { ...contact, version: 3 } } as never)
    await form.get('form').trigger('submit')
    await flushPromises()
    expect(patch.mock.calls[0]?.[1]).toMatchObject({
      individual: { givenNames: 'Robin', familyName: 'Heron' },
      version: 2,
    })
    expect(form.emitted('saved')).toHaveLength(1)
  })
})
