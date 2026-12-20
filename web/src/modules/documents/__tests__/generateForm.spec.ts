import { beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import PrimeVue from 'primevue/config'
import Select from 'primevue/select'
import GenerateForm from '../components/GenerateForm.vue'
import type { Generated, GenerateFormInput } from '../api'

const push = vi.fn<(to: unknown) => void>()
vi.mock('vue-router', () => ({ useRouter: () => ({ push }) }))
vi.mock('../api', async (original) => ({
  ...(await original<typeof import('../api')>()),
  listTemplates: async () => ({
    templates: [
      { id: 1, name: 'Letter', approvedVersionNumber: 1, sources: [] },
      { id: 2, name: 'Simple will', approvedVersionNumber: 1, sources: ['will'] },
      { id: 3, name: 'Unapproved', approvedVersionNumber: '', sources: [] },
    ],
  }),
  getTemplate: async () => ({
    versions: [{ status: 'approved', body: '{{will.name}} of {{input.address}}' }],
  }),
}))

const generate = vi.fn<(id: number, input: GenerateFormInput) => Promise<Generated>>()
async function open(props: object = {}) {
  const form = mount(GenerateForm, {
    props: { generate, ...props },
    global: { plugins: [PrimeVue] },
  })
  await flushPromises()
  return form
}

describe('generating a document', () => {
  beforeEach(() => {
    generate.mockReset().mockResolvedValue({ document: { id: 9 } } as Generated)
  })

  it('offers a will its own templates, and a matter the others', async () => {
    const offered = async (props: object) =>
      (await open(props)).findComponent(Select).props('options')
    expect(await offered({ source: 'will' })).toEqual([{ label: 'Simple will', value: 2 }])
    expect(await offered({})).toEqual([{ label: 'Letter', value: 1 }])
  })

  it('asks for what the template needs, sends it, and opens the document', async () => {
    const form = await open({ source: 'will', title: 'Will of Ann' })
    await form.find('form').trigger('submit')
    expect(form.text()).toContain('Choose a template.')
    expect(generate).not.toHaveBeenCalled()

    form.findComponent(Select).vm.$emit('update:modelValue', 2)
    await flushPromises()
    await form.findAll('input').at(-1)!.setValue('1 Example Street')
    await form.find('form').trigger('submit')
    await flushPromises()
    expect(generate).toHaveBeenCalledWith(2, {
      documentId: undefined,
      title: 'Will of Ann',
      inputs: { address: '1 Example Street' },
    })
    expect(push).toHaveBeenCalledWith({ name: 'document', params: { id: 9 } })
  })
})
