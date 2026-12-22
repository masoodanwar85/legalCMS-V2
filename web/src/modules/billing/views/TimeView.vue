<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import DataTable, { type DataTablePageEvent } from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import Card from 'primevue/card'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import { listMatters, type MatterSummary } from '@/modules/matters/api'
import {
  formatMinutes,
  formatMoney,
  labelOf,
  listTime,
  runningTimer,
  startTimer,
  stateBadge,
  stopTimer,
  type BillingState,
  type TimeEntry,
  type Timer,
} from '../api'
import TimeEntryDialog from '../components/TimeEntryDialog.vue'

/**
 * The signed-in fee earner's time, with a timer. Stopping the timer records
 * the time on its matter, rounded to the matter's billing unit. Unbilled time
 * can be corrected, charged at more or less, or written off.
 */
const auth = useAuthStore()
const canRecord = computed(() => auth.can('billing.manage'))

const rows = ref<TimeEntry[]>([])
const loading = ref(false)
const failure = ref<string | null>(null)
const total = ref(0)
const page = ref(1)
const perPage = ref(25)
/** The time entry being changed. */
const changing = ref<number | null>(null)
const state = ref<'' | BillingState>('')

const stateOptions = [
  { label: 'Any', value: '' },
  { label: 'Unbilled', value: 'unbilled' },
  { label: 'On a draft', value: 'reserved' },
  { label: 'Billed', value: 'billed' },
  { label: 'Written off', value: 'written_off' },
]

async function load() {
  loading.value = true
  failure.value = null
  try {
    const result = await listTime({ mine: true, state: state.value }, page.value, perPage.value)
    rows.value = result.items
    total.value = result.meta.total
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

watch(state, () => {
  page.value = 1
  load()
})

function onPage(event: DataTablePageEvent) {
  page.value = event.page + 1
  perPage.value = event.rows
  load()
}

// ---- timer -------------------------------------------------------------------------------

const timer = ref<Timer | null>(null)
const matters = ref<MatterSummary[]>([])
const matterId = ref<number | null>(null)
const description = ref('')
const busy = ref(false)
const elapsed = ref('')
let ticking: ReturnType<typeof setInterval> | undefined

const matterOptions = computed(() =>
  matters.value.map((m) => ({ label: `${m.matterNumber} ${m.title}`, value: m.id })),
)

function tick() {
  if (!timer.value) {
    elapsed.value = ''
    return
  }
  const seconds = Math.max(0, Math.floor((Date.now() - Date.parse(timer.value.startedAt)) / 1000))
  const h = Math.floor(seconds / 3600)
  const m = Math.floor((seconds % 3600) / 60)
  const s = seconds % 60
  elapsed.value = `${h}:${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}`
}

async function loadTimer() {
  try {
    timer.value = await runningTimer()
    if (!timer.value && canRecord.value) {
      matters.value = (await listMatters({ status: 'open' }, 1, 100)).items
    }
    tick()
  } catch (e) {
    failure.value = messageOf(e)
  }
}

async function start() {
  if (!matterId.value) return
  busy.value = true
  try {
    timer.value = await startTimer(matterId.value, description.value || undefined)
    description.value = ''
    tick()
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

async function stop() {
  if (!timer.value) return
  busy.value = true
  try {
    await stopTimer(timer.value.id)
    timer.value = null
    await Promise.all([load(), loadTimer()])
  } catch (e) {
    failure.value = messageOf(e)
    // A closed or walled matter stops the timer without recording time.
    await loadTimer()
  } finally {
    busy.value = false
  }
}

onMounted(() => {
  load()
  if (canRecord.value) loadTimer()
  ticking = setInterval(tick, 1000)
})
onUnmounted(() => clearInterval(ticking))
</script>

<template>
  <div class="page">
    <div class="head">
      <h1>My time</h1>
      <Select v-model="state" :options="stateOptions" option-label="label" option-value="value" />
    </div>

    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

    <Card v-if="canRecord" class="block">
      <template #title>Timer</template>
      <template #content>
        <div v-if="timer" class="row">
          <strong class="clock">{{ elapsed }}</strong>
          <span>{{
            timer.matterHidden ? 'A matter no longer open to you' : timer.description
          }}</span>
          <Button label="Stop and record" icon="pi pi-stop" :loading="busy" @click="stop" />
        </div>
        <form v-else class="row" @submit.prevent="start">
          <Select
            v-model="matterId"
            :options="matterOptions"
            option-label="label"
            option-value="value"
            filter
            placeholder="Matter"
            class="grow"
          />
          <InputText v-model="description" placeholder="What you are doing" class="grow" />
          <Button
            type="submit"
            label="Start"
            icon="pi pi-play"
            :disabled="!matterId"
            :loading="busy"
          />
        </form>
      </template>
    </Card>

    <DataTable
      :value="rows"
      :loading="loading"
      lazy
      paginator
      :rows="perPage"
      :total-records="total"
      :rows-per-page-options="[10, 25, 50]"
      data-key="id"
      @page="onPage"
    >
      <template #empty>No time recorded.</template>
      <Column field="workDate" header="Date" />
      <Column header="Matter">
        <template #body="{ data }">{{ data.matterNumber }} {{ data.matterTitle }}</template>
      </Column>
      <Column field="description" header="Work" />
      <Column header="Time">
        <template #body="{ data }">{{ formatMinutes(data.chargeableMinutes) }}</template>
      </Column>
      <Column header="Amount">
        <template #body="{ data }">
          <span v-if="data.chargeBasis === 'hourly'">{{ formatMoney(data.billableAmount) }}</span>
          <span v-else class="hint">{{ labelOf(data.chargeBasis) }}</span>
        </template>
      </Column>
      <Column header="">
        <template #body="{ data }">
          <Tag
            :value="stateBadge(data.billingState).label"
            :severity="stateBadge(data.billingState).severity"
          />
        </template>
      </Column>
      <Column v-if="canRecord" header="">
        <template #body="{ data }">
          <Button
            v-if="data.billingState === 'unbilled'"
            icon="pi pi-pencil"
            text
            size="small"
            aria-label="Change time"
            @click="changing = data.id"
          />
        </template>
      </Column>
    </DataTable>

    <TimeEntryDialog :entry-id="changing" @close="changing = null" @saved="load" />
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
.block {
  margin-bottom: 1rem;
}
.row {
  display: flex;
  align-items: center;
  gap: 0.75rem;
}
.grow {
  flex: 1;
}
.clock {
  font-variant-numeric: tabular-nums;
  font-size: 1.25rem;
}
.hint {
  color: var(--p-text-muted-color);
}
</style>
