import { afterEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import PrimeVue from 'primevue/config'
import MattersReportView from '../views/MattersReportView.vue'
import TimeReportView from '../views/TimeReportView.vue'
import UnpaidBillsView from '../views/UnpaidBillsView.vue'
import { periodOf } from '../api'

describe('periods', () => {
  it('run from the first day to the last, the current ones to today', () => {
    expect(periodOf('this-month', '2026-12-22')).toEqual({ from: '2026-12-01', to: '2026-12-22' })
    expect(periodOf('last-month', '2026-12-22')).toEqual({ from: '2026-11-01', to: '2026-11-30' })
    expect(periodOf('last-month', '2028-03-31')).toEqual({ from: '2028-02-01', to: '2028-02-29' })
    expect(periodOf('last-month', '2027-01-05')).toEqual({ from: '2026-12-01', to: '2026-12-31' })
  })

  it('start the financial year on 1 July', () => {
    expect(periodOf('this-year', '2026-12-22')).toEqual({ from: '2026-07-01', to: '2026-12-22' })
    expect(periodOf('this-year', '2026-06-30')).toEqual({ from: '2025-07-01', to: '2026-06-30' })
    expect(periodOf('this-year', '2026-07-01')).toEqual({ from: '2026-07-01', to: '2026-07-01' })
    expect(periodOf('last-year', '2026-12-22')).toEqual({ from: '2025-07-01', to: '2026-06-30' })
  })
})

const answers = (data: unknown, status = 200) =>
  vi.fn<(path: string) => Promise<Response>>(async () => {
    return new Response(
      JSON.stringify(status === 200 ? { data } : { error: { code: 'x', message: 'Not today.' } }),
      { status },
    )
  })

async function show(view: Parameters<typeof mount>[0], fetcher: ReturnType<typeof answers>) {
  vi.stubGlobal('fetch', fetcher)
  const page = mount(view, {
    global: { plugins: [PrimeVue], stubs: { RouterLink: RouterLinkStub } },
  })
  await flushPromises()
  return page
}

afterEach(() => vi.unstubAllGlobals())

const excel = (page: Awaited<ReturnType<typeof show>>) =>
  page.findAll('button').find((b) => b.text().includes('Download Excel'))!

describe('unpaid bills', () => {
  const totals = {
    notDue: '0.00',
    days1to30: '330.00',
    days31to60: '0.00',
    days61to90: '0.00',
    over90: '1100.50',
    total: '1430.50',
  }

  it('shows each client and the totals', async () => {
    const page = await show(
      UnpaidBillsView,
      answers({
        today: '2026-12-22',
        invoiceCount: 2,
        totals,
        clients: [{ clientId: 7, clientName: 'Ben Beta', totals, invoices: [] }],
      }),
    )
    expect(page.text()).toContain('Ben Beta')
    expect(page.find('tfoot').text()).toContain('$1,430.50')
    expect(page.find('tfoot').text()).toContain('–')
    // Once each, though the totals arrive after the table is drawn.
    expect(page.findAll('thead th').map((th) => th.text())).toEqual([
      '',
      'Client',
      'Not yet due',
      '1 to 30 days',
      '31 to 60 days',
      '61 to 90 days',
      'Over 90 days',
      'Total owing',
    ])
    expect(excel(page).attributes('disabled')).toBeUndefined()
  })

  it('never says nothing is owing when it could not find out', async () => {
    const page = await show(UnpaidBillsView, answers(null, 500))
    expect(page.text()).toContain('Not today.')
    expect(page.text()).not.toContain('Nothing is owing')
    expect(excel(page).attributes('disabled')).toBeDefined()
  })
})

describe('time per person', () => {
  it('asks again when a date changes, and not for dates the wrong way round', async () => {
    const fetcher = answers({ today: '', from: '', to: '', totals: {}, people: [] })
    const page = await show(TimeReportView, fetcher)
    expect(fetcher).toHaveBeenCalledTimes(1)
    expect(page.text()).toContain('No time was recorded')

    const [from, to] = page.findAll('input[type="date"]')
    await from!.setValue('2026-06-01')
    await to!.setValue('2026-06-30')
    await flushPromises()
    expect(fetcher.mock.lastCall![0]).toBe('/api/v1/time-report?from=2026-06-01&to=2026-06-30')

    const asked = fetcher.mock.calls.length
    await from!.setValue('2026-07-15')
    await flushPromises()
    expect(fetcher).toHaveBeenCalledTimes(asked)
    expect(page.text()).toContain('on or before the last')
    expect(excel(page).attributes('disabled')).toBeDefined()
  })
})

describe('matters by status', () => {
  it('names the matters with no lawyer', async () => {
    const counts = { open: 2, onHold: 1, closed: 4, total: 7 }
    const page = await show(
      MattersReportView,
      answers({
        today: '',
        by: 'lawyer',
        totals: counts,
        groups: [{ id: 0, name: '', ...counts }],
      }),
    )
    expect(page.text()).toContain('No responsible lawyer')
    expect(page.find('tfoot').text()).toBe('Total2147')
    expect(page.findAll('thead th')).toHaveLength(5)
  })
})
