import { describe, expect, it } from 'vitest'
import { defineComponent, h, ref } from 'vue'
import { flushPromises, mount } from '@vue/test-utils'
import { createMemoryHistory, createRouter } from 'vue-router'
import { usePageTabs } from '../usePageTabs'

async function open(address: string) {
  const router = createRouter({
    history: createMemoryHistory(),
    routes: [{ path: '/', component: { render: () => null } }],
  })
  await router.push(address)
  const id = ref('1')
  let page!: ReturnType<typeof usePageTabs<'first' | 'second'>>
  const Page = defineComponent({
    setup() {
      page = usePageTabs(
        () => id.value,
        () => [{ value: 'first' }, { value: 'second' }],
      )
      return () => h('div')
    },
  })
  mount(Page, { global: { plugins: [router] } })
  return { page, router, id }
}

describe("a page's tabs", () => {
  it('takes the tab from the address, and the first when it names none it has', async () => {
    expect((await open('/?tab=second')).page.tab.value).toBe('second')
    expect((await open('/?tab=nonsense')).page.tab.value).toBe('first')
  })

  it('keeps visited tabs until another record is shown', async () => {
    const { page, router, id } = await open('/')
    let started = false
    await page.startOn('second', () => (started = true))
    expect(started).toBe(true)
    expect(router.currentRoute.value.query.tab).toBe('second')
    expect([...page.opened.value]).toEqual(['first', 'second'])

    id.value = '2'
    await flushPromises()
    expect([...page.opened.value]).toEqual(['second'])
  })
})
