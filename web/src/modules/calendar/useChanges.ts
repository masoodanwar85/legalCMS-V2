import { ref } from 'vue'
import { useConfirm } from 'primevue/useconfirm'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'

/**
 * The changes a card makes to its proceeding: do one, then have the page read
 * the proceeding again. Holds what the card shows meanwhile and when it fails.
 */
export function useChanges(reload: () => Promise<void>) {
  const confirm = useConfirm()
  const busy = ref(false)
  const failure = ref<string | null>(null)
  const errors = ref<Record<string, string>>({})

  /** True when the change was made. */
  async function run(work: () => Promise<unknown>): Promise<boolean> {
    busy.value = true
    failure.value = null
    errors.value = {}
    try {
      await work()
      await reload()
      return true
    } catch (e) {
      errors.value = fieldErrorsOf(e)
      failure.value = isStale(e)
        ? 'Someone else changed this. Reload the page to see their changes.'
        : messageOf(e)
      return false
    } finally {
      busy.value = false
    }
  }

  function confirmRemove(what: string, work: () => Promise<unknown>) {
    confirm.require({
      header: 'Remove',
      message: `Remove ${what}?`,
      icon: 'pi pi-exclamation-triangle',
      rejectProps: { label: 'Keep it', severity: 'secondary', text: true },
      acceptProps: { label: 'Remove', severity: 'danger' },
      accept: () => run(work),
    })
  }

  /** Before a form opens: nothing said about an earlier one stays. */
  function clear() {
    failure.value = null
    errors.value = {}
  }

  return { clear, busy, failure, errors, run, confirmRemove }
}
