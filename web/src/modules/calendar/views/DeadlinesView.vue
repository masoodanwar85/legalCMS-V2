<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import DataTable, { type DataTablePageEvent, type DataTableRowClickEvent } from 'primevue/datatable'
import Column from 'primevue/column'
import Select from 'primevue/select'
import SelectButton from 'primevue/selectbutton'
import Checkbox from 'primevue/checkbox'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { messageOf } from '@/modules/admin/errors'
import {
  deadlineBadge,
  labelOf,
  listDeadlines,
  whenOf,
  type Deadline,
  type DeadlineFilters,
} from '../api'

/**
 * Legal deadlines across the matters this user may see. Each one carries the
 * source of its date; one not yet checked by a second person is flagged.
 */
const route = useRoute()
const router = useRouter()

const rows = ref<Deadline[]>([])
const total = ref(0)
const page = ref(1)
const perPage = ref(25)
const loading = ref(false)
const failure = ref<string | null>(null)

type Whose = 'all' | 'mine' | 'unassigned'
// The dashboard links here with ?whose=mine or ?whose=unassigned.
const whose = ref<Whose>(
  route.query.whose === 'mine' || route.query.whose === 'unassigned' ? route.query.whose : 'all',
)
const whoseOptions = [
  { label: 'Everyone', value: 'all' },
  { label: 'Mine', value: 'mine' },
  { label: 'Unassigned on my matters', value: 'unassigned' },
]
const due = ref<DeadlineFilters['due']>('')
const dueOptions = [
  { label: 'Any date', value: '' },
  { label: 'Overdue', value: 'overdue' },
  { label: 'Due within a week', value: 'week' },
  { label: 'Due within a month', value: 'month' },
  { label: 'Reminders due', value: 'reminders' },
]
const status = ref('open')
const statusOptions = [
  { label: 'Open', value: 'open' },
  { label: 'Met', value: 'met' },
  { label: 'Vacated', value: 'vacated' },
  { label: 'All', value: 'all' },
]
const unverified = ref(false)

async function load() {
  loading.value = true
  failure.value = null
  try {
    const result = await listDeadlines(
      {
        mine: whose.value === 'mine',
        unassigned: whose.value === 'unassigned',
        due: due.value,
        status: status.value,
        unverified: unverified.value,
      },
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
  router.push({ name: 'deadline', params: { id: (event.data as Deadline).id } })
}

onMounted(load)
</script>

<template>
  <div class="page">
    <h1>Deadlines</h1>
    <p class="hint">
      Court, statutory and other legal deadlines. Each date is entered with its source and checked
      by a second person. Nothing here is calculated.
    </p>

    <div class="filters">
      <SelectButton
        v-model="whose"
        :options="whoseOptions"
        option-label="label"
        option-value="value"
        :allow-empty="false"
        aria-label="Whose deadlines"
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
      <label class="check">
        <Checkbox v-model="unverified" binary input-id="unverified" @change="refilter" />
        <span>Not yet verified</span>
      </label>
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
      <Column header="Due">
        <template #body="{ data }">
          {{
            whenOf(
              (data as Deadline).dueOn,
              (data as Deadline).dueTime,
              (data as Deadline).timezone,
            )
          }}
          <Tag
            v-if="deadlineBadge(data as Deadline)"
            :value="deadlineBadge(data as Deadline)!.label"
            :severity="deadlineBadge(data as Deadline)!.severity"
          />
        </template>
      </Column>
      <Column header="Deadline" class="clip">
        <template #body="{ data }">{{ (data as Deadline).title }}</template>
      </Column>
      <Column header="Matter" class="clip">
        <template #body="{ data }">
          {{ (data as Deadline).matterNumber }} {{ (data as Deadline).matterTitle }}
        </template>
      </Column>
      <Column header="Kind">
        <template #body="{ data }">{{ labelOf((data as Deadline).kind) }}</template>
      </Column>
      <Column header="Responsible" class="clip">
        <template #body="{ data }">{{ (data as Deadline).responsibleName }}</template>
      </Column>
      <Column header="Verified">
        <template #body="{ data }">
          <Tag
            v-if="(data as Deadline).verified"
            value="Verified"
            severity="success"
            :title="`By ${(data as Deadline).verifiedBy}`"
          />
          <Tag
            v-else-if="(data as Deadline).status === 'open'"
            value="Not verified"
            severity="warn"
          />
        </template>
      </Column>
      <template #empty>No deadlines found.</template>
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
  align-items: center;
  gap: 0.5rem;
  margin-bottom: 1rem;
}
.check {
  display: flex;
  align-items: center;
  gap: 0.35rem;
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
