import { describe, expect, it, vi } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import { ApiError, saveDownload } from '@/api/client'
import { cashEffect, residueTotal, type Entitlement, type Estate } from '../api'
import { printForm, readLines } from '../estateForms'
import { readValues, startValues, type Field, type FormSpec } from '../forms'
import FormDialog from '../components/FormDialog.vue'

vi.mock('@/api/client', async (original) => ({
  ...(await original<typeof import('@/api/client')>()),
  saveDownload: vi.fn<() => Promise<void>>(async () => {}),
}))

const share = (shareNumerator: number | null, shareDenominator: number | null) => ({
  shareNumerator,
  shareDenominator,
})

describe('shares of the residue', () => {
  it('adds them exactly', () => {
    expect(residueTotal([share(1, 3), share(1, 3), share(1, 3)])).toBe('1')
    expect(residueTotal([share(1, 2), share(1, 3), share(1, 6)])).toBe('1')
    expect(residueTotal([share(33, 100), share(33, 100), share(33, 100)])).toBe('99/100')
    expect(residueTotal([share(1, 1), share(1, 2)])).toBe('3/2')
    expect(residueTotal([share(1, 2), share(null, 2)])).toBe('')
  })
})

describe('what an entry does to cash', () => {
  it('follows the kind, turned round for a reversal', () => {
    expect(cashEffect({ kind: 'income', amount: '5.00', reversesId: '' })).toBe('5.00')
    expect(cashEffect({ kind: 'expense', amount: '5.00', reversesId: '' })).toBe('-5.00')
    expect(cashEffect({ kind: 'realisation', amount: '5.00', reversesId: 3 })).toBe('-5.00')
    expect(cashEffect({ kind: 'distribution', amount: '5.00', reversesId: 3 })).toBe('5.00')
    expect(cashEffect({ kind: 'transfer_in_kind', amount: '5.00', reversesId: '' })).toBe('')
  })
})

describe('forms', () => {
  const fields: Field[] = [
    { name: 'deceasedName', label: 'Who', kind: 'person' },
    { name: 'willId', label: 'Will', kind: 'pick' },
    { name: 'inEstate', label: 'In', kind: 'flag' },
  ]

  it('sends a contact with its name, and a typed name without a contact', () => {
    const contact = readValues(fields, { deceasedName: { label: 'Ann', value: 7 }, willId: null })
    expect(contact.input).toMatchObject({ deceasedName: 'Ann', contactId: 7, willId: 0 })
    expect(readValues(fields, { deceasedName: 'Bob' }).input).toMatchObject({
      deceasedName: 'Bob',
      contactId: 0,
    })
  })

  it('refuses text typed into a pick but not chosen', () => {
    expect(readValues(fields, { willId: 'Ann' }).errors).toHaveProperty('willId')
  })

  it('starts from a record, with its contact', () => {
    const spec: FormSpec = {
      title: '',
      fields,
      submitLabel: '',
      save: vi.fn<FormSpec['save']>(),
      values: { deceasedName: 'Ann', contactId: 7, inEstate: false },
    }
    expect(startValues(spec)).toEqual({
      deceasedName: { label: 'Ann', value: 7 },
      willId: null,
      inEstate: false,
    })
  })

  it('plans only for the beneficiaries given an amount', () => {
    expect(readLines({ 'line-1': ' 5 ', 'line-2': '' }, [{ id: 1 }, { id: 2 }, { id: 3 }])).toEqual(
      [{ entitlementId: 1, amount: '5' }],
    )
  })

  it('keeps the same key when a refused posting is tried again, and shows every refusal', async () => {
    const save = vi
      .fn<FormSpec['save']>()
      .mockRejectedValueOnce(
        new ApiError(422, 'invalid', 'No', { amount: 'Too much', status: 'Not now' }),
      )
      .mockResolvedValueOnce({})
    const spec: FormSpec = {
      title: 'Pay',
      fields: [{ name: 'amount', label: 'Amount', kind: 'money' }],
      submitLabel: 'Record',
      save,
    }
    const wrapper = mount(FormDialog, {
      props: { modelValue: spec },
      global: {
        stubs: {
          Dialog: { template: '<div><slot /></div>' },
          InputText: true,
          Message: { template: '<p><slot /></p>' },
          Button: true,
        },
      },
    })
    await wrapper.find('form').trigger('submit')
    await flushPromises()
    expect(wrapper.text()).toContain('Too much')
    expect(wrapper.text()).toContain('Not now')
    expect(wrapper.emitted('done')).toBeUndefined()

    await wrapper.find('form').trigger('submit')
    await flushPromises()
    expect(wrapper.emitted('done')).toHaveLength(1)
    expect(save.mock.calls[1]?.[1]).toBe(save.mock.calls[0]?.[1])
  })
})

describe('printing the account', () => {
  const person = (id: number, contactId: number | '', beneficiaryName: string) =>
    ({ id, contactId, beneficiaryName }) as Entitlement
  const spec = printForm({
    id: 5,
    entitlements: [
      person(1, 7, 'Ann'),
      person(2, 7, 'Ann'),
      person(3, '', 'Bob'),
      person(4, '', 'Bob'),
    ],
  } as Estate)

  it('lists a person entitled to several things once, but not two who share a typed name', () => {
    expect(spec.fields[0]?.choices?.map((c) => c.value)).toEqual(['all', 1, 3, 4])
  })

  it('asks for everyone’s copy, or one person’s', async () => {
    await spec.save({ copyFor: 'all' }, '')
    await spec.save({ copyFor: 3 }, '')
    expect(vi.mocked(saveDownload).mock.calls).toEqual([
      ['/estate-account-pdfs/5'],
      ['/estate-account-pdfs/5?entitlementId=3'],
    ])
  })
})
