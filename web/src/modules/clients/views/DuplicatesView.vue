<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import Message from 'primevue/message'
import { messageOf } from '@/modules/admin/errors'
import { listDuplicates, type Contact, type DuplicatePair } from '../api'

/** Contacts that may have been recorded twice, for someone to look at. Nothing is merged from here. */
const router = useRouter()
const pairs = ref<DuplicatePair[]>([])
const more = ref(false)
const loading = ref(true)
const failure = ref<string | null>(null)

onMounted(async () => {
  try {
    const found = await listDuplicates()
    pairs.value = found.pairs
    more.value = found.more
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
})

/** What tells two contacts of one name apart. */
const details = (contact: Contact) =>
  [
    contact.client.clientNumber && `client ${contact.client.clientNumber}`,
    contact.individual?.dateOfBirth && `born ${contact.individual.dateOfBirth}`,
    contact.organisation?.abn && `ABN ${contact.organisation.abn}`,
    contact.emails[0]?.email,
    contact.phones[0]?.number,
    contact.status === 'archived' && 'archived',
  ]
    .filter(Boolean)
    .join(' · ')

const compare = ({ contacts: [a, b] }: DuplicatePair) => {
  // Keep the client, or else the one recorded first; the next screen can swap them.
  const [keep, gone] = b.client.id && !a.client.id ? [b, a] : [a, b]
  return router.push({ name: 'contact-merge', query: { keep: keep.id, gone: gone.id } })
}
</script>

<template>
  <div class="page">
    <header class="head">
      <h1>Possible duplicates</h1>
      <p>
        Contacts with the same name, former name, alias, ABN or ACN. Two people can share a name:
        give each their date of birth and the pair leaves this list.
      </p>
    </header>

    <Message v-if="failure" severity="error">{{ failure }}</Message>
    <Message v-if="more" severity="info">
      These are the first {{ pairs.length }}. More will show as you deal with them.
    </Message>

    <DataTable v-if="!failure" :value="pairs" :loading="loading">
      <template #empty>{{ loading ? 'Looking…' : 'No likely duplicates.' }}</template>
      <Column v-for="side in [0, 1] as const" :key="side" :header="side ? 'And' : 'Contact'">
        <template #body="{ data }">
          <RouterLink
            :to="{
              name: 'contact',
              params: { id: (data as DuplicatePair).contacts[side].id },
            }"
            >{{ (data as DuplicatePair).contacts[side].displayName }}</RouterLink
          >
          <small>{{ details((data as DuplicatePair).contacts[side]) }}</small>
        </template>
      </Column>
      <Column header="Why">
        <template #body="{ data }">{{
          (data as DuplicatePair).reason === 'number' ? 'Same ABN or ACN' : 'Same name'
        }}</template>
      </Column>
      <Column header="">
        <template #body="{ data }">
          <Button label="Compare" size="small" text @click="compare(data as DuplicatePair)" />
        </template>
      </Column>
    </DataTable>
  </div>
</template>

<style scoped>
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.head p {
  margin: 0.25rem 0 1rem;
  color: var(--p-text-muted-color);
}
small {
  display: block;
  color: var(--p-text-muted-color);
}
</style>
