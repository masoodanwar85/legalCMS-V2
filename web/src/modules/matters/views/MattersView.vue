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
import { labelOf, listMatters, severityOfStatus, type MatterSummary } from '../api'

/**
 * The matters this user may see. A matter is opened from an accepted
 * enquiry, so there is no "new" button here.
 */
const router = useRouter()

const rows = ref<MatterSummary[]>([])
const total = ref(0)
const page = ref(1)
const perPage = ref(25)
const loading = ref(false)
const failure = ref<string | null>(null)

const search = ref('')
const status = ref('open')
const statuses = [
  { label: 'Open', value: 'open' },
  { label: 'On hold', value: 'on_hold' },
  { label: 'Closed', value: 'closed' },
  { label: 'All', value: '' },
]

async function load() {
  loading.value = true
  failure.value = null
  try {
    const result = await listMatters(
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
  router.push({ name: 'matter', params: { id: (event.data as MatterSummary).id } })
}

onMounted(load)
</script>

<template>
  <div class="page">
    <header class="head">
      <h1>Matters</h1>
      <Button
        label="Enquiries"
        icon="pi pi-inbox"
        severity="secondary"
        outlined
        @click="router.push({ name: 'enquiries' })"
      />
    </header>
    <p class="hint">A matter is opened from an accepted enquiry whose conflict check is cleared.</p>

    <form class="filters" @submit.prevent="refilter">
      <InputText
        v-model="search"
        placeholder="Matter number, title or client"
        aria-label="Search matters"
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
      <Column header="Number">
        <template #body="{ data }">
          {{ (data as MatterSummary).matterNumber }}
          <i
            v-if="(data as MatterSummary).restricted"
            class="pi pi-lock"
            title="Restricted"
            aria-label="Restricted"
          />
        </template>
      </Column>
      <Column field="title" header="Title" class="clip" />
      <Column field="clientNames" header="Clients" class="clip" />
      <Column field="typeName" header="Type" />
      <Column field="stageName" header="Stage" />
      <Column field="responsibleName" header="Responsible" />
      <Column field="openedOn" header="Opened" />
      <Column header="Status">
        <template #body="{ data }">
          <Tag
            :value="labelOf((data as MatterSummary).status)"
            :severity="severityOfStatus[(data as MatterSummary).status]"
          />
        </template>
      </Column>
      <template #empty>No matters found.</template>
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
.hint {
  color: var(--p-text-muted-color);
  margin: 0.25rem 0 1rem;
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
:deep(td.clip) {
  max-width: 20rem;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
</style>
