<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import DataTable, { type DataTablePageEvent, type DataTableRowClickEvent } from 'primevue/datatable'
import Column from 'primevue/column'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { messageOf } from '@/modules/admin/errors'
import { listRecords, recordBadge, type RecordState, type RecordSummary } from '../api'

/**
 * Closed files and matters on a legal hold, by how long they are kept. A list
 * for a person to look through: nothing is removed from here.
 */
const router = useRouter()

const rows = ref<RecordSummary[]>([])
const total = ref(0)
const page = ref(1)
const perPage = ref(25)
const loading = ref(false)
const failure = ref<string | null>(null)

const state = ref<RecordState | ''>('ended')
const states = [
  { label: 'Period ended', value: 'ended' },
  { label: 'On a legal hold', value: 'held' },
  { label: 'No period set', value: 'no_period' },
  { label: 'Still keeping', value: 'keeping' },
  { label: 'Permanent', value: 'permanent' },
  { label: 'All', value: '' },
]

async function load() {
  loading.value = true
  failure.value = null
  try {
    const result = await listRecords(state.value, page.value, perPage.value)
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
  router.push({ name: 'matter', params: { id: (event.data as RecordSummary).matterId } })
}

onMounted(load)
</script>

<template>
  <div class="page">
    <h1>Closed files</h1>
    <p class="hint">
      How long each closed file is kept, from the periods in Setup. Nothing is removed
      automatically.
    </p>

    <div class="filters">
      <Select
        v-model="state"
        :options="states"
        option-label="label"
        option-value="value"
        aria-label="Show"
        @change="refilter"
      />
    </div>

    <Message v-if="failure" severity="error">{{ failure }}</Message>

    <DataTable
      :value="rows"
      :loading="loading"
      lazy
      paginator
      :rows="perPage"
      :total-records="total"
      :rows-per-page-options="[10, 25, 50]"
      data-key="matterId"
      row-hover
      class="clickable"
      @page="onPage"
      @row-click="open"
    >
      <Column field="matterNumber" header="Number" />
      <Column field="title" header="Title" class="clip" />
      <Column field="typeName" header="Type" />
      <Column field="closedOn" header="Closed" />
      <Column header="Keep until">
        <template #body="{ data }">
          {{ (data as RecordSummary).keepUntil || '—' }}
        </template>
      </Column>
      <Column header="Status">
        <template #body="{ data }">
          <Tag
            :value="recordBadge((data as RecordSummary).state).label"
            :severity="recordBadge((data as RecordSummary).state).severity"
          />
        </template>
      </Column>
      <template #empty>No files to show.</template>
    </DataTable>
  </div>
</template>

<style scoped>
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.hint {
  color: var(--p-text-muted-color);
  margin: 0.25rem 0 1rem;
}
.filters {
  margin-bottom: 1rem;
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
