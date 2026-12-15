<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import DataTable, { type DataTablePageEvent, type DataTableRowClickEvent } from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import { labelOf, listEnquiries, nameOfParty, type EnquirySummary } from '../intake'

const router = useRouter()
const auth = useAuthStore()
const canManage = computed(() => auth.can('intake.manage'))

const rows = ref<EnquirySummary[]>([])
const total = ref(0)
const page = ref(1)
const perPage = ref(25)
const loading = ref(false)
const failure = ref<string | null>(null)

const search = ref('')
const status = ref('open')
const statuses = [
  { label: 'Open', value: 'open' },
  { label: 'Accepted', value: 'accepted' },
  { label: 'Converted', value: 'converted' },
  { label: 'Declined', value: 'declined' },
  { label: 'Withdrawn', value: 'withdrawn' },
  { label: 'All', value: '' },
]

const severityOf: Record<string, string> = {
  open: 'info',
  accepted: 'success',
  converted: 'success',
  declined: 'secondary',
  withdrawn: 'secondary',
}

async function load() {
  loading.value = true
  failure.value = null
  try {
    const result = await listEnquiries(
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

function open(event: DataTableRowClickEvent) {
  router.push({ name: 'enquiry', params: { id: (event.data as EnquirySummary).id } })
}

const partiesOf = (row: EnquirySummary) =>
  row.parties
    .filter((p) => p.role === 'prospective_client')
    .map(nameOfParty)
    .join(', ')

onMounted(load)
</script>

<template>
  <div class="page">
    <header class="head">
      <h1>Enquiries</h1>
      <Button
        v-if="canManage"
        label="New enquiry"
        icon="pi pi-plus"
        @click="router.push({ name: 'enquiry-new' })"
      />
    </header>

    <form class="filters" @submit.prevent="refilter">
      <InputText
        v-model="search"
        placeholder="Party name, email, phone or summary"
        aria-label="Search enquiries"
      />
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
      <Column header="Received">
        <template #body="{ data }">{{ (data as EnquirySummary).receivedAt.slice(0, 10) }}</template>
      </Column>
      <Column header="Prospective clients">
        <template #body="{ data }">{{ partiesOf(data as EnquirySummary) }}</template>
      </Column>
      <Column field="summary" header="Summary" class="summary" />
      <Column header="Source">
        <template #body="{ data }">{{ labelOf((data as EnquirySummary).source) }}</template>
      </Column>
      <Column header="Urgent">
        <template #body="{ data }">
          <Tag
            v-if="(data as EnquirySummary).urgentDate"
            severity="warn"
            :value="(data as EnquirySummary).urgentDate"
          />
        </template>
      </Column>
      <Column header="Status">
        <template #body="{ data }">
          <Tag
            :value="labelOf((data as EnquirySummary).status)"
            :severity="severityOf[(data as EnquirySummary).status]"
          />
        </template>
      </Column>
      <template #empty>No enquiries found.</template>
    </DataTable>
  </div>
</template>

<style scoped>
.head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 1rem;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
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
:deep(td.summary) {
  max-width: 24rem;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
</style>
