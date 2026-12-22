<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import AutoComplete, {
  type AutoCompleteCompleteEvent,
  type AutoCompleteOptionSelectEvent,
} from 'primevue/autocomplete'
import Button from 'primevue/button'
import Card from 'primevue/card'
import Message from 'primevue/message'
import { useToast } from 'primevue/usetoast'
import { useConfirm } from 'primevue/useconfirm'
import { isStale, messageOf } from '@/modules/admin/errors'
import {
  listContacts,
  mergeContacts,
  planMerge,
  type Address,
  type Contact,
  type ContactInput,
  type ContactSummary,
  type MergePlan,
} from '../api'

/**
 * Merge one contact into another: both side by side, what the result would
 * be, and why not when the API refuses. The two are in the address, so Back
 * from either contact returns here.
 */
const props = defineProps<{ keep: number; gone: number }>()

const router = useRouter()
const toast = useToast()
const confirm = useConfirm()

const plan = ref<MergePlan | null>(null)
const failure = ref<string | null>(null)
const busy = ref(false)

const choose = (keep: number, gone: number) =>
  router.replace({
    name: 'contact-merge',
    query: { keep: keep || undefined, gone: gone || undefined },
  })

let latest = 0

async function load() {
  const mine = ++latest
  plan.value = null
  failure.value = null
  if (!props.keep || !props.gone) return
  try {
    const got = await planMerge(props.keep, props.gone)
    if (mine === latest) plan.value = got
  } catch (e) {
    if (mine === latest) failure.value = messageOf(e)
  }
}

watch(() => [props.keep, props.gone], load, { immediate: true })

// ---- finding the two --------------------------------------------------------

const suggestions = ref<ContactSummary[]>([])

async function search(event: AutoCompleteCompleteEvent) {
  try {
    const found = await listContacts({ q: event.query }, 1, 10)
    suggestions.value = found.items.filter((c) => c.id !== props.keep && c.id !== props.gone)
  } catch {
    suggestions.value = []
  }
}

const label = (contact: ContactSummary | string) =>
  typeof contact === 'string'
    ? contact
    : [contact.displayName, contact.client?.clientNumber, contact.primaryEmail]
        .filter(Boolean)
        .join(' · ')

const picked = (side: 'keep' | 'gone', event: AutoCompleteOptionSelectEvent) => {
  const { id } = event.value as ContactSummary
  return side === 'keep' ? choose(id, props.gone) : choose(props.keep, id)
}

// ---- side by side -----------------------------------------------------------

const address = (a: Partial<Address>) =>
  [a.line1, a.line2, a.suburb, a.state, a.postcode].filter(Boolean).join(', ')

type Shown = Contact | Partial<ContactInput>

const ROWS: [string, (c: Shown) => string | undefined][] = [
  ['Given names', (c) => c.individual?.givenNames],
  ['Middle names', (c) => c.individual?.middleNames],
  ['Family name', (c) => c.individual?.familyName],
  ['Known as', (c) => c.individual?.preferredName],
  ['Date of birth', (c) => c.individual?.dateOfBirth],
  ['Date of death', (c) => c.individual?.dateOfDeath],
  ['Occupation', (c) => c.individual?.occupation],
  ['Legal name', (c) => c.organisation?.legalName],
  ['Trading name', (c) => c.organisation?.tradingName],
  ['ABN', (c) => c.organisation?.abn],
  ['ACN', (c) => c.organisation?.acn],
  ['Addresses', (c) => c.addresses?.map(address).join('\n')],
  ['Emails', (c) => c.emails?.map((e) => e.email).join('\n')],
  ['Phones', (c) => c.phones?.map((p) => p.number).join('\n')],
  ['Also known as', (c) => c.aliases?.join('\n')],
  ['Notes', (c) => c.notes],
  ['Status', (c) => c.status],
]

/** The merged contact's client number is the kept one's, or the other's when it has none. */
const clientNumber = (p: MergePlan) => p.keep.client.clientNumber ?? p.gone.client.clientNumber

const rows = computed(() => {
  const p = plan.value
  if (!p) return []
  const all = ROWS.map(([field, read]) => ({
    field,
    keep: read(p.keep) ?? '',
    gone: read(p.gone) ?? '',
    result: read(p.result) ?? '',
  }))
  all.unshift({
    field: 'Client number',
    keep: p.keep.client.clientNumber ?? '',
    gone: p.gone.client.clientNumber ?? '',
    result: clientNumber(p) ?? '',
  })
  return all.filter((row) => row.keep || row.gone || row.result)
})
const ready = computed(() => !!plan.value && !plan.value.refusals.length)

function ask() {
  const p = plan.value
  if (!p) return
  confirm.require({
    header: 'Merge these contacts?',
    message: `“${p.gone.displayName}” will be deleted, and everything recorded against it moved to “${p.keep.displayName}”. This cannot be undone.`,
    icon: 'pi pi-exclamation-triangle',
    rejectProps: { label: 'Cancel', severity: 'secondary', text: true },
    acceptProps: { label: 'Merge', severity: 'danger' },
    accept: () => merge(p),
  })
}

async function merge(p: MergePlan) {
  busy.value = true
  try {
    const kept = await mergeContacts(p.keep, p.gone)
    toast.add({ severity: 'success', summary: 'Merged', detail: kept.displayName, life: 4000 })
    await router.replace({ name: 'contact', params: { id: kept.id } })
  } catch (e) {
    toast.add({ severity: 'error', summary: 'Not merged', detail: messageOf(e), life: 8000 })
    if (isStale(e)) await load()
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <div class="page">
    <header class="head">
      <h1>Merge two contacts</h1>
      <p>
        For one person or organisation recorded twice. Spouses, or a parent and child of the same
        name, are two contacts: never merge them.
      </p>
    </header>

    <div class="pickers">
      <label>
        Keep
        <span v-if="plan" class="chosen">{{ plan.keep.displayName }}</span>
        <AutoComplete
          input-id="merge-keep"
          :suggestions="suggestions"
          :option-label="label"
          :placeholder="keep ? 'Choose a different one' : 'Search contacts'"
          @complete="search"
          @option-select="picked('keep', $event)"
        />
      </label>
      <Button
        icon="pi pi-arrow-right-arrow-left"
        label="Swap"
        severity="secondary"
        text
        :disabled="!keep || !gone"
        @click="choose(gone, keep)"
      />
      <label>
        Merge into it, then delete
        <span v-if="plan" class="chosen">{{ plan.gone.displayName }}</span>
        <AutoComplete
          input-id="merge-gone"
          :suggestions="suggestions"
          :option-label="label"
          :placeholder="gone ? 'Choose a different one' : 'Search contacts'"
          @complete="search"
          @option-select="picked('gone', $event)"
        />
      </label>
    </div>

    <Message v-if="failure" severity="error">{{ failure }}</Message>

    <template v-if="plan">
      <Message v-for="refusal in plan.refusals" :key="refusal" severity="warn">
        {{ refusal }}
      </Message>

      <Card>
        <template #content>
          <table class="compare">
            <thead>
              <tr>
                <th></th>
                <th scope="col">
                  Keep:
                  <RouterLink :to="{ name: 'contact', params: { id: plan.keep.id } }">{{
                    plan.keep.displayName
                  }}</RouterLink>
                </th>
                <th scope="col">
                  Delete:
                  <RouterLink :to="{ name: 'contact', params: { id: plan.gone.id } }">{{
                    plan.gone.displayName
                  }}</RouterLink>
                </th>
                <th v-if="ready" scope="col">Afterwards</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="row in rows" :key="row.field">
                <th scope="row">{{ row.field }}</th>
                <td>{{ row.keep }}</td>
                <td>{{ row.gone }}</td>
                <td v-if="ready" :class="{ changed: row.result !== row.keep }">{{ row.result }}</td>
              </tr>
            </tbody>
          </table>

          <p v-if="ready" class="hint">
            Matters, enquiries, documents, relationships and identity checks recorded against “{{
              plan.gone.displayName
            }}” move to “{{ plan.keep.displayName }}”.
          </p>
          <Button
            label="Merge"
            icon="pi pi-clone"
            severity="danger"
            :disabled="!ready"
            :loading="busy"
            @click="ask"
          />
        </template>
      </Card>
    </template>
  </div>
</template>

<style scoped>
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.head p,
.hint {
  margin: 0.25rem 0 1rem;
  color: var(--p-text-muted-color);
}
.pickers {
  display: flex;
  flex-wrap: wrap;
  align-items: end;
  gap: 1rem;
  margin-bottom: 1rem;
}
.pickers label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
  font-size: 0.875rem;
}
.chosen {
  font-size: 1rem;
  font-weight: 600;
}
.compare {
  width: 100%;
  border-collapse: collapse;
  margin-bottom: 1rem;
}
.compare th,
.compare td {
  text-align: left;
  vertical-align: top;
  padding: 0.5rem 0.75rem;
  border-bottom: 1px solid var(--p-content-border-color);
  white-space: pre-line;
  overflow-wrap: anywhere;
}
.changed {
  font-weight: 600;
}
</style>
