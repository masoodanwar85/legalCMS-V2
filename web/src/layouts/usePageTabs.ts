import { computed, nextTick, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'

/**
 * The tabs of a page about one record. The tab is in the address
 * (`?tab=money`), so Back and a shared link return to it; the first tab needs
 * no address of its own. `opened` holds the tabs visited for this record: cards
 * load when their tab is first opened and then stay, so a half-written form
 * survives a look at another tab.
 */
export function usePageTabs<T extends string>(id: () => string, tabs: () => { value: T }[]) {
  const route = useRoute()
  const router = useRouter()

  const first = () => tabs()[0]!.value
  const tab = computed<T>(() => tabs().find((t) => t.value === route.query.tab)?.value ?? first())

  const opened = ref(new Set<string>())
  watch(
    [id, tab],
    ([now], [before]) => {
      if (now !== before) opened.value = new Set()
      opened.value.add(tab.value)
    },
    { immediate: true },
  )

  const show = (value: string | number) =>
    router.push({ query: value === first() ? {} : { tab: String(value) } })

  /** Open a tab, then one of its forms. */
  async function startOn(where: T, start: () => void) {
    if (tab.value !== where) await show(where)
    await nextTick()
    start()
  }

  return { tab, opened, show, startOn }
}
