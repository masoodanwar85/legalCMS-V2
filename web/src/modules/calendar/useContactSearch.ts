import { ref } from 'vue'
import type { AutoCompleteCompleteEvent } from 'primevue/autocomplete'
import { listContacts, type ContactSummary } from '@/modules/clients/api'

/** The contacts an AutoComplete offers for what was typed. */
export function useContactSearch() {
  const matches = ref<ContactSummary[]>([])
  async function find(event: AutoCompleteCompleteEvent) {
    try {
      matches.value = (await listContacts({ q: event.query, status: 'active' }, 1, 10)).items
    } catch {
      matches.value = []
    }
  }
  return { matches, find }
}

/** What an AutoComplete holds: one chosen from the list, or only typed. */
export type ContactPick = ContactSummary | string | null
export const pickedId = (pick: ContactPick): number | null =>
  pick && typeof pick === 'object' ? pick.id : null
