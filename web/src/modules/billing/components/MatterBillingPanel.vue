<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import InputNumber from 'primevue/inputnumber'
import Select from 'primevue/select'
import Checkbox from 'primevue/checkbox'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import type { Matter } from '@/modules/matters/api'
import {
  PAID_FROM,
  createDisbursement,
  formatMinutes,
  formatMoney,
  labelOf,
  listDisbursements,
  listInvoices,
  listTime,
  matterBilling,
  recordTime,
  stateBadge,
  type Disbursement,
  type Invoice,
  type MatterBilling,
  type PaidFrom,
  type TaxCode,
  type TimeEntry,
} from '../api'
import ChooseWorkDialog from './ChooseWorkDialog.vue'
import TimeEntryDialog from './TimeEntryDialog.vue'

/**
 * A matter's billing: what it has cost so far against the estimate, its
 * time and disbursements, and its invoices. Record time or a disbursement,
 * put unbilled time right, or start a draft invoice from the work chosen.
 */
const props = defineProps<{ matter: Matter }>()

const auth = useAuthStore()
const router = useRouter()
const canManage = computed(() => auth.can('billing.manage'))
const closed = computed(() => props.matter.status === 'closed')

const summary = ref<MatterBilling | null>(null)
const time = ref<TimeEntry[]>([])
const outlays = ref<Disbursement[]>([])
const invoices = ref<Invoice[]>([])
const failure = ref<string | null>(null)
const busy = ref(false)
const mode = ref<'none' | 'time' | 'disbursement'>('none')
const errors = ref<Record<string, string>>({})
/** Time entries shown before the rest are asked for. */
const FEW = 5
const allTime = ref(false)

async function load() {
  failure.value = null
  try {
    const [found, entries, costs, bills] = await Promise.all([
      matterBilling(props.matter.id),
      listTime({ matterId: props.matter.id }, 1, 50),
      listDisbursements(props.matter.id),
      listInvoices({ matterId: props.matter.id }, 1, 50),
    ])
    summary.value = found
    time.value = entries.items
    outlays.value = costs.items
    invoices.value = bills.items
  } catch (e) {
    failure.value = messageOf(e)
  }
}

watch(() => props.matter.id, load, { immediate: true })

const today = () => new Date().toLocaleDateString('en-CA', { timeZone: 'Australia/Sydney' })

// ---- time ------------------------------------------------------------------------------

const timeForm = reactive({
  workDate: today(),
  durationMinutes: 6 as number | null,
  description: '',
  chargeable: true,
})

async function saveTime() {
  busy.value = true
  errors.value = {}
  try {
    await recordTime({
      matterId: props.matter.id,
      workDate: timeForm.workDate,
      durationMinutes: timeForm.durationMinutes ?? 0,
      description: timeForm.description,
      chargeable: timeForm.chargeable,
    })
    Object.assign(timeForm, { durationMinutes: 6, description: '', chargeable: true })
    mode.value = 'none'
    await load()
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (!Object.keys(errors.value).length) failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

// ---- disbursements ---------------------------------------------------------------------

const paidFromOptions = PAID_FROM.map((p) => ({
  label: p === 'firm' ? 'Firm (billed to the client)' : `${labelOf(p)} (not billed)`,
  value: p,
}))
const taxOptions = [
  { label: 'GST', value: 'gst' },
  { label: 'GST-free', value: 'gst_free' },
]
const outlayForm = reactive({
  incurredOn: today(),
  description: '',
  supplier: '',
  amountExGst: '',
  taxCode: 'gst' as TaxCode,
  paidFrom: 'firm' as PaidFrom,
})

async function saveDisbursement() {
  busy.value = true
  errors.value = {}
  try {
    await createDisbursement({ ...outlayForm, matterId: props.matter.id })
    Object.assign(outlayForm, { description: '', supplier: '', amountExGst: '' })
    mode.value = 'none'
    await load()
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (!Object.keys(errors.value).length) failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

// ---- invoices --------------------------------------------------------------------------

const choosing = ref(false)
/** The time entry being changed. */
const changing = ref<number | null>(null)

const openInvoice = (id: number) => router.push({ name: 'invoice', params: { id } })

defineExpose({ start: (what: 'time' | 'disbursement') => (mode.value = what) })
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Billing</span>
        <div v-if="canManage && mode === 'none'" class="actions">
          <Button
            label="Add disbursement"
            size="small"
            severity="secondary"
            outlined
            :disabled="closed"
            @click="mode = 'disbursement'"
          />
          <Button
            label="Draft invoice"
            size="small"
            severity="secondary"
            outlined
            @click="choosing = true"
          />
          <Button label="Record time" size="small" :disabled="closed" @click="mode = 'time'" />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <div v-if="summary" class="tiles">
        <div>
          <span class="hint small">Unbilled time</span>
          <strong>{{ formatMoney(summary.unbilledTime) }}</strong>
        </div>
        <div>
          <span class="hint small">Unbilled disbursements</span>
          <strong>{{ formatMoney(summary.unbilledDisbursements) }}</strong>
        </div>
        <div>
          <span class="hint small">Billed</span>
          <strong>{{ formatMoney(summary.billed) }}</strong>
        </div>
        <div>
          <span class="hint small">Owing</span>
          <strong>{{ formatMoney(summary.outstanding) }}</strong>
        </div>
        <div v-if="'amountExGst' in summary.estimate">
          <span class="hint small">Estimate used</span>
          <strong>
            {{ summary.estimateUsedPercent }}% of {{ formatMoney(summary.estimate.amountExGst) }}
          </strong>
          <Tag v-if="summary.overEstimate" value="Over estimate" severity="danger" />
        </div>
      </div>

      <form v-if="mode === 'time'" class="grid" @submit.prevent="saveTime">
        <label>
          Date
          <InputText v-model="timeForm.workDate" type="date" :invalid="!!errors.workDate" />
          <small v-if="errors.workDate" class="error">{{ errors.workDate }}</small>
        </label>
        <label>
          Minutes
          <InputNumber
            v-model="timeForm.durationMinutes"
            :min="1"
            :max="1440"
            :invalid="!!errors.durationMinutes"
          />
          <small v-if="errors.durationMinutes" class="error">{{ errors.durationMinutes }}</small>
        </label>
        <label class="wide">
          What was done
          <InputText v-model="timeForm.description" :invalid="!!errors.description" />
          <small v-if="errors.description" class="error">{{ errors.description }}</small>
        </label>
        <label class="check">
          <Checkbox v-model="timeForm.chargeable" binary />
          Chargeable
        </label>
        <small v-if="errors.staffId" class="wide error">{{ errors.staffId }}</small>
        <div class="wide row">
          <Button type="submit" label="Record" size="small" :loading="busy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="mode = 'none'" />
        </div>
      </form>

      <form v-if="mode === 'disbursement'" class="grid" @submit.prevent="saveDisbursement">
        <label>
          Date
          <InputText v-model="outlayForm.incurredOn" type="date" :invalid="!!errors.incurredOn" />
          <small v-if="errors.incurredOn" class="error">{{ errors.incurredOn }}</small>
        </label>
        <label>
          Amount before GST
          <InputText
            v-model="outlayForm.amountExGst"
            inputmode="decimal"
            placeholder="0.00"
            :invalid="!!errors.amountExGst"
          />
          <small v-if="errors.amountExGst" class="error">{{ errors.amountExGst }}</small>
        </label>
        <label class="wide">
          Description
          <InputText v-model="outlayForm.description" :invalid="!!errors.description" />
          <small v-if="errors.description" class="error">{{ errors.description }}</small>
        </label>
        <label>
          Supplier
          <InputText v-model="outlayForm.supplier" />
        </label>
        <label>
          GST
          <Select
            v-model="outlayForm.taxCode"
            :options="taxOptions"
            option-label="label"
            option-value="value"
          />
        </label>
        <label class="wide">
          Paid by
          <Select
            v-model="outlayForm.paidFrom"
            :options="paidFromOptions"
            option-label="label"
            option-value="value"
          />
        </label>
        <div class="wide row">
          <Button type="submit" label="Add" size="small" :loading="busy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="mode = 'none'" />
        </div>
      </form>

      <h4>Time</h4>
      <DataTable :value="allTime ? time : time.slice(0, FEW)" data-key="id" size="small">
        <template #empty>No time recorded.</template>
        <Column field="workDate" header="Date" />
        <Column field="staffName" header="By" />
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
        <Column v-if="canManage" header="">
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

      <Button
        v-if="time.length > FEW"
        :label="allTime ? 'Show the latest only' : `Show all ${time.length} entries`"
        text
        size="small"
        @click="allTime = !allTime"
      />

      <h4>Disbursements</h4>
      <DataTable :value="outlays" data-key="id" size="small">
        <template #empty>No disbursements.</template>
        <Column field="incurredOn" header="Date" />
        <Column field="description" header="Description" />
        <Column header="Paid by">
          <template #body="{ data }">{{ labelOf(data.paidFrom) }}</template>
        </Column>
        <Column header="Amount">
          <template #body="{ data }"
            >{{ formatMoney(data.amountExGst) }} + GST {{ formatMoney(data.gstAmount) }}</template
          >
        </Column>
        <Column header="">
          <template #body="{ data }">
            <Tag
              :value="stateBadge(data.billingState).label"
              :severity="stateBadge(data.billingState).severity"
            />
          </template>
        </Column>
      </DataTable>

      <h4>Invoices</h4>
      <ul class="list">
        <li v-for="i in invoices" :key="i.id" @click="openInvoice(i.id)">
          <i class="pi pi-file" aria-hidden="true" />
          <span class="title">
            {{ i.invoiceNumber || 'Draft' }}
            <span class="hint small">
              {{ formatMoney(i.total) }}
              <template v-if="i.status === 'issued'">
                · {{ formatMoney(i.outstanding) }} owing</template
              >
            </span>
          </span>
          <Tag :value="labelOf(i.status)" :severity="i.status === 'issued' ? 'success' : 'info'" />
        </li>
        <li v-if="!invoices.length" class="hint">No invoices.</li>
      </ul>

      <ChooseWorkDialog
        v-model:visible="choosing"
        :matter-id="matter.id"
        @done="(made) => openInvoice(made.id)"
      />
      <TimeEntryDialog :entry-id="changing" @close="changing = null" @saved="load" />
    </template>
  </Card>
</template>

<style scoped>
.hint {
  color: var(--p-text-muted-color);
}
.small {
  font-size: 0.875rem;
}
h4 {
  margin: 1rem 0 0.5rem;
}
.tiles {
  display: flex;
  flex-wrap: wrap;
  gap: 1.5rem;
  margin-bottom: 0.75rem;
}
.tiles div {
  display: flex;
  flex-direction: column;
  gap: 0.15rem;
}
.list {
  list-style: none;
  padding: 0;
  margin: 0;
}
.list li {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.35rem 0;
  cursor: pointer;
  border-bottom: 1px solid var(--p-content-border-color);
}
.list li:hover {
  background: var(--p-content-hover-background);
}
.title {
  flex: 1;
  display: flex;
  flex-direction: column;
}
.row {
  display: flex;
  gap: 0.5rem;
}
.grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.75rem;
  margin: 0.5rem 0;
}
.grid label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.grid label.check {
  flex-direction: row;
  align-items: center;
  gap: 0.5rem;
}
.wide {
  grid-column: 1 / -1;
}
.error {
  color: var(--p-red-500);
}
</style>
