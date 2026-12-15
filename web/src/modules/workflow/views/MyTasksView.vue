<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import DataTable, { type DataTablePageEvent, type DataTableRowClickEvent } from 'primevue/datatable'
import Column from 'primevue/column'
import Select from 'primevue/select'
import SelectButton from 'primevue/selectbutton'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { messageOf } from '@/modules/admin/errors'
import {
  assigneeNames,
  dueBadge,
  labelOf,
  listTasks,
  severityOfStatus,
  type Task,
  type TaskFilters,
} from '../api'

/**
 * Tasks across the matters this user may see: their own by default, or
 * everyone's. Matters behind an ethical wall are left out by the API.
 */
const router = useRouter()

const rows = ref<Task[]>([])
const total = ref(0)
const page = ref(1)
const perPage = ref(25)
const loading = ref(false)
const failure = ref<string | null>(null)

const whose = ref<'mine' | 'all'>('mine')
const whoseOptions = [
  { label: 'My tasks', value: 'mine' },
  { label: 'Everyone', value: 'all' },
]
const due = ref<TaskFilters['due']>('')
const dueOptions = [
  { label: 'Any due date', value: '' },
  { label: 'Overdue', value: 'overdue' },
  { label: 'Due today', value: 'today' },
  { label: 'Due this week', value: 'week' },
  { label: 'Reminders due', value: 'reminders' },
]
const status = ref('active')
const statusOptions = [
  { label: 'Open or awaiting approval', value: 'active' },
  { label: 'Open', value: 'open' },
  { label: 'Awaiting approval', value: 'awaiting_approval' },
  { label: 'Done', value: 'done' },
  { label: 'Cancelled', value: 'cancelled' },
  { label: 'All', value: 'all' },
]

async function load() {
  loading.value = true
  failure.value = null
  try {
    const result = await listTasks(
      { mine: whose.value === 'mine', due: due.value, status: status.value },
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
  router.push({ name: 'task', params: { id: (event.data as Task).id } })
}

onMounted(load)
</script>

<template>
  <div class="page">
    <h1>Tasks</h1>
    <p class="hint">
      Working dates for the firm's own tasks. Court and statutory deadlines are kept separately.
    </p>

    <div class="filters">
      <SelectButton
        v-model="whose"
        :options="whoseOptions"
        option-label="label"
        option-value="value"
        :allow-empty="false"
        aria-label="Whose tasks"
        @change="refilter"
      />
      <Select
        v-model="due"
        :options="dueOptions"
        option-label="label"
        option-value="value"
        aria-label="Due"
        @change="refilter"
      />
      <Select
        v-model="status"
        :options="statusOptions"
        option-label="label"
        option-value="value"
        aria-label="Status"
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
      data-key="id"
      row-hover
      class="clickable"
      @page="onPage"
      @row-click="open"
    >
      <Column header="Task" class="clip">
        <template #body="{ data }">
          {{ (data as Task).title }}
          <i
            v-if="(data as Task).blocked"
            class="pi pi-lock"
            title="Waiting for another task"
            aria-label="Waiting for another task"
          />
        </template>
      </Column>
      <Column header="Matter" class="clip">
        <template #body="{ data }">
          {{ (data as Task).matterNumber }} {{ (data as Task).matterTitle }}
        </template>
      </Column>
      <Column header="Assigned to" class="clip">
        <template #body="{ data }">{{ assigneeNames(data as Task) }}</template>
      </Column>
      <Column header="Due">
        <template #body="{ data }">
          {{ (data as Task).dueOn }}
          <Tag
            v-if="dueBadge(data as Task)"
            :value="dueBadge(data as Task)!.label"
            :severity="dueBadge(data as Task)!.severity"
          />
          <Tag v-if="(data as Task).escalatedAt" value="Escalated" severity="danger" />
        </template>
      </Column>
      <Column header="Priority">
        <template #body="{ data }">{{ labelOf((data as Task).priority) }}</template>
      </Column>
      <Column header="Status">
        <template #body="{ data }">
          <Tag
            :value="labelOf((data as Task).status)"
            :severity="severityOfStatus[(data as Task).status]"
          />
        </template>
      </Column>
      <template #empty>No tasks found.</template>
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
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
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
:deep(td .p-tag) {
  margin-left: 0.25rem;
}
</style>
