<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import DataTable, { type DataTablePageEvent, type DataTableRowClickEvent } from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { messageOf } from '@/modules/admin/errors'
import { listClients, type Client } from '../api'

const router = useRouter()

const rows = ref<Client[]>([])
const total = ref(0)
const page = ref(1)
const perPage = ref(25)
const loading = ref(false)
const failure = ref<string | null>(null)

const search = ref('')
const status = ref('active')
const statuses = [
  { label: 'Active', value: 'active' },
  { label: 'Former', value: 'former' },
  { label: 'All', value: '' },
]

async function load() {
  loading.value = true
  failure.value = null
  try {
    const result = await listClients(
      { q: search.value.trim(), status: status.value },
      page.value,
      perPage.value,
    )
    rows.value = result.items
    total.value = result.meta.total
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

function refilter() {
  page.value = 1
  load()
}

function onPage(event: DataTablePageEvent) {
  page.value = event.page + 1
  perPage.value = event.rows
  load()
}

// A client is a contact: its page is the contact's page.
function open(event: DataTableRowClickEvent) {
  router.push({ name: 'contact', params: { id: (event.data as Client).contactId } })
}

onMounted(load)
</script>

<template>
  <div class="page">
    <header class="head">
      <h1>Clients</h1>
    </header>
    <p class="intro">To open a new client, find the contact and choose “Make client”.</p>

    <form class="filters" @submit.prevent="refilter">
      <InputText v-model="search" placeholder="Name or client number" aria-label="Search clients" />
      <Select
        v-model="status"
        :options="statuses"
        option-label="label"
        option-value="value"
        aria-label="Status"
        @change="refilter"
      />
      <Button type="submit" label="Search" icon="pi pi-search" severity="secondary" />
    </form>

    <Message v-if="failure" severity="error">{{ failure }}</Message>

    <DataTable
      :value="rows"
      :loading="loading"
      lazy
      paginator
      :rows="perPage"
      :total-records="total"
      :rows-per-page-options="[10, 25, 50]"
      data-key="id"
      row-hover
      class="clickable"
      @page="onPage"
      @row-click="open"
    >
      <Column field="clientNumber" header="Number" />
      <Column field="contactName" header="Name" />
      <Column field="openedOn" header="Opened" />
      <Column header="Status">
        <template #body="{ data }">
          <Tag
            :value="(data as Client).status"
            :severity="(data as Client).status === 'active' ? 'success' : 'secondary'"
          />
        </template>
      </Column>
      <template #empty>No clients found.</template>
    </DataTable>
  </div>
</template>

<style scoped>
.head {
  display: flex;
  justify-content: space-between;
  align-items: center;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.intro {
  color: var(--p-text-muted-color);
}
.filters {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  margin-bottom: 1rem;
}
.filters input {
  min-width: 18rem;
}
.clickable :deep(tbody tr) {
  cursor: pointer;
}
</style>
