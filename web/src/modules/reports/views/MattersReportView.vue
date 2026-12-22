<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import Select from 'primevue/select'
import { messageOf } from '@/modules/admin/errors'
import ReportPage from '../components/ReportPage.vue'
import {
  downloadMattersReport,
  MATTER_GROUPINGS,
  mattersReport,
  type MatterGrouping,
  type MattersReport,
  type StatusCounts,
} from '../api'

/** How many matters are open, on hold and closed, by lawyer, type, area or stage. */
const by = ref<MatterGrouping>('lawyer')
const report = ref<MattersReport | null>(null)
const failure = ref<string | null>(null)
const loading = ref(false)

const grouping = computed(() => MATTER_GROUPINGS.find((g) => g.value === by.value)!)

const COLUMNS: { key: keyof StatusCounts; label: string }[] = [
  { key: 'open', label: 'Open' },
  { key: 'onHold', label: 'On hold' },
  { key: 'closed', label: 'Closed' },
  { key: 'total', label: 'Total' },
]

// Footers on the columns, not a ColumnGroup: see UnpaidBillsView.
const totals = computed(() => (report.value?.groups.length ? report.value.totals : undefined))

let latest = 0

async function load() {
  // Whatever is still on its way is for another choice.
  const mine = ++latest
  loading.value = true
  failure.value = null
  report.value = null
  try {
    const got = await mattersReport(by.value)
    if (mine === latest) report.value = got
  } catch (e) {
    if (mine === latest) failure.value = messageOf(e)
  } finally {
    if (mine === latest) loading.value = false
  }
}

watch(by, load, { immediate: true })
</script>

<template>
  <ReportPage
    title="Matters by status"
    covers="Only matters you can see are counted. The Excel file also lists them."
    :failure="failure"
    :download="() => downloadMattersReport(by)"
    :not-ready="!report"
  >
    <template #choices>
      <label>
        Count by
        <Select
          v-model="by"
          :options="MATTER_GROUPINGS"
          option-label="label"
          option-value="value"
          aria-label="Count by"
        />
      </label>
    </template>

    <DataTable v-if="!failure" :value="report?.groups ?? []" :loading="loading" data-key="id">
      <template #empty>{{ loading ? 'Loading…' : 'No matters.' }}</template>
      <Column :header="grouping.label" :footer="totals && 'Total'">
        <template #body="{ data }">{{ data.name || grouping.none }}</template>
      </Column>
      <Column
        v-for="column in COLUMNS"
        :key="column.key"
        :field="column.key"
        :header="column.label"
        :footer="totals && String(totals[column.key])"
        header-class="num"
        body-class="num"
        footer-class="num"
      />
    </DataTable>
  </ReportPage>
</template>
