<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import ColumnGroup from 'primevue/columngroup'
import Row from 'primevue/row'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import { messageOf } from '@/modules/admin/errors'
import { formatMinutes, formatMoney } from '@/modules/billing/api'
import { sydneyToday } from '@/modules/trust/api'
import ReportPage from '../components/ReportPage.vue'
import {
  downloadTimeReport,
  periodOf,
  PERIODS,
  timeReport,
  type Period,
  type PeriodName,
  type TimeReport,
  type TimeTotals,
} from '../api'

/** Time recorded in a period by each person, and what became of it. A person opens to their matters. */
const period = ref<Period>(periodOf('this-month', sydneyToday()))
const report = ref<TimeReport | null>(null)
const failure = ref<string | null>(null)
const loading = ref(false)
const expanded = ref({})

/** The named period the dates are, if they are one. */
const named = computed<PeriodName | null>({
  get: () => {
    const today = sydneyToday()
    const same = ({ from, to }: Period) => from === period.value.from && to === period.value.to
    return PERIODS.find((p) => same(periodOf(p.value, today)))?.value ?? null
  },
  set: (name) => {
    if (name) period.value = periodOf(name, sydneyToday())
  },
})

// A date being typed is empty until it is whole.
const makesSense = computed(
  () => !!period.value.from && !!period.value.to && period.value.from <= period.value.to,
)

let latest = 0

async function load() {
  // Whatever is still on its way is for other dates.
  const mine = ++latest
  failure.value = null
  report.value = null
  expanded.value = {}
  loading.value = makesSense.value
  if (!makesSense.value) return
  try {
    const got = await timeReport(period.value)
    if (mine === latest) report.value = got
  } catch (e) {
    if (mine === latest) failure.value = messageOf(e)
  } finally {
    if (mine === latest) loading.value = false
  }
}

watch(period, load, { deep: true, immediate: true })

const COLUMNS: { header: string; show: (row: TimeTotals) => string }[] = [
  { header: 'Time', show: (row) => time(row.minutes) },
  { header: 'Not charged', show: (row) => time(row.noChargeMinutes) },
  { header: 'Fixed fee', show: (row) => time(row.fixedFeeMinutes) },
  { header: 'Written off', show: (row) => time(row.writtenOffMinutes) },
  { header: 'By the hour', show: (row) => time(row.hourlyMinutes) },
  { header: 'Billed', show: (row) => worth(row.billedAmount) },
  { header: 'On a draft', show: (row) => worth(row.reservedAmount) },
  { header: 'Not yet billed', show: (row) => worth(row.unbilledAmount) },
]

/** A dash for nothing, so the rest stands out. */
const time = (minutes: number) => (minutes ? formatMinutes(minutes) : '–')
const worth = (amount: string) => (Number(amount) ? formatMoney(amount) : '–')

const empty = computed(() => {
  if (loading.value) return 'Loading…'
  return makesSense.value
    ? 'No time was recorded for these days.'
    : 'Choose a first day on or before the last.'
})
</script>

<template>
  <ReportPage
    title="Time per person"
    covers="Time recorded for work done on these days, rounded up to the billing unit. Amounts are before GST, after any write-up or write-down. Only matters you can see are counted."
    :failure="failure"
    :download="() => downloadTimeReport(period)"
    :not-ready="!report"
  >
    <template #choices>
      <label>
        Period
        <Select
          v-model="named"
          :options="PERIODS"
          option-label="label"
          option-value="value"
          placeholder="Other dates"
          aria-label="Period"
        />
      </label>
      <label>From<InputText v-model="period.from" type="date" /></label>
      <label>To<InputText v-model="period.to" type="date" /></label>
    </template>

    <DataTable
      v-if="!failure"
      v-model:expanded-rows="expanded"
      :value="report?.people ?? []"
      :loading="loading"
      data-key="staffId"
    >
      <template #empty>{{ empty }}</template>
      <Column expander style="width: 3rem" />
      <Column field="staffName" header="Person" />
      <Column
        v-for="column in COLUMNS"
        :key="column.header"
        :header="column.header"
        header-class="num"
        body-class="num"
      >
        <template #body="{ data }">{{ column.show(data) }}</template>
      </Column>

      <template #expansion="{ data }">
        <DataTable :value="data.matters" data-key="matterId" size="small">
          <Column header="Matter">
            <template #body="{ data: matter }">
              {{ matter.matterNumber }} {{ matter.matterTitle }}
            </template>
          </Column>
          <Column
            v-for="column in COLUMNS"
            :key="column.header"
            :header="column.header"
            header-class="num"
            body-class="num"
          >
            <template #body="{ data: matter }">{{ column.show(matter) }}</template>
          </Column>
        </DataTable>
      </template>

      <ColumnGroup v-if="report?.people.length" type="footer">
        <Row>
          <Column footer="Total" :colspan="2" />
          <Column
            v-for="column in COLUMNS"
            :key="column.header"
            :footer="column.show(report.totals)"
            footer-class="num"
          />
        </Row>
      </ColumnGroup>
    </DataTable>
  </ReportPage>
</template>
