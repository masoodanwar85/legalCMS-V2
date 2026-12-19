<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import DataTable, { type DataTablePageEvent } from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import Card from 'primevue/card'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import {
  PAYMENT_METHODS,
  allocatePayment,
  formatMoney,
  listInvoices,
  listPayments,
  newIdempotencyKey,
  recordPayment,
  reversePayment,
  type Invoice,
  type Payment,
  type PaymentMethod,
} from '../api'

/**
 * Payments received into the office account, and which invoices they
 * settle. A payment entered in error is reversed with a reason, never
 * deleted. Trust money is not recorded here; a payment by "TRUST" came from a
 * trust ledger and is reversed there.
 */
const auth = useAuthStore()
const canRecord = computed(() => auth.can('billing.payments'))

const rows = ref<Payment[]>([])
const loading = ref(false)
const failure = ref<string | null>(null)
const total = ref(0)
const page = ref(1)
const perPage = ref(25)

async function load() {
  loading.value = true
  failure.value = null
  try {
    const result = await listPayments({}, page.value, perPage.value)
    rows.value = result.items
    total.value = result.meta.total
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

onMounted(load)

function onPage(event: DataTablePageEvent) {
  page.value = event.page + 1
  perPage.value = event.rows
  load()
}

// ---- record ------------------------------------------------------------------------------

const today = () => new Date().toLocaleDateString('en-CA', { timeZone: 'Australia/Sydney' })
const methodOptions = PAYMENT_METHODS.map((m) => ({ label: m.toUpperCase(), value: m }))
const owing = ref<Invoice[]>([])
const invoiceOptions = computed(() =>
  owing.value.map((i) => ({
    label: `${i.invoiceNumber}: ${i.billToName} (${formatMoney(i.outstanding)} owing)`,
    value: i.id,
  })),
)
const mode = ref<'none' | 'record' | 'allocate' | 'reverse'>('none')
const busy = ref(false)
const errors = ref<Record<string, string>>({})
const form = reactive({
  receivedOn: today(),
  amount: '',
  paymentMethod: 'eft' as PaymentMethod,
  reference: '',
  payerName: '',
  invoiceId: null as number | null,
})
const target = reactive({
  id: 0,
  version: 0,
  invoiceId: null as number | null,
  amount: '',
  reason: '',
})

// One key per payment the user starts entering; a retry sends it again.
let paymentKey = ''

async function loadOwing() {
  try {
    owing.value = (await listInvoices({ unpaid: true }, 1, 100)).items
  } catch (e) {
    failure.value = messageOf(e)
  }
}

async function startRecord() {
  paymentKey = newIdempotencyKey()
  Object.assign(form, {
    receivedOn: today(),
    amount: '',
    reference: '',
    payerName: '',
    invoiceId: null,
  })
  errors.value = {}
  mode.value = 'record'
  await loadOwing()
}

async function startAllocate(payment: Payment) {
  Object.assign(target, {
    id: payment.id,
    version: payment.version,
    invoiceId: null,
    amount: payment.unallocated,
  })
  errors.value = {}
  mode.value = 'allocate'
  await loadOwing()
}

function startReverse(payment: Payment) {
  Object.assign(target, { id: payment.id, version: payment.version, reason: '' })
  errors.value = {}
  mode.value = 'reverse'
}

async function attempt(work: () => Promise<unknown>) {
  busy.value = true
  errors.value = {}
  try {
    await work()
    mode.value = 'none'
    await load()
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (isStale(e)) {
      failure.value = 'This payment changed since you opened it. The list has been reloaded.'
      mode.value = 'none'
      await load()
    } else if (!Object.keys(errors.value).length) {
      failure.value = messageOf(e)
    }
  } finally {
    busy.value = false
  }
}

const save = () =>
  attempt(() =>
    recordPayment(
      {
        receivedOn: form.receivedOn,
        amount: form.amount,
        paymentMethod: form.paymentMethod,
        reference: form.reference || undefined,
        payerName: form.payerName || undefined,
        allocations: form.invoiceId ? [{ invoiceId: form.invoiceId, amount: form.amount }] : [],
      },
      paymentKey,
    ),
  )
const allocate = () =>
  attempt(() => allocatePayment(target.id, target.invoiceId ?? 0, target.amount))
const reverse = () => attempt(() => reversePayment(target.id, target.reason, target.version))
</script>

<template>
  <div class="page">
    <div class="head">
      <h1>Payments</h1>
      <Button v-if="canRecord" label="Record payment" icon="pi pi-plus" @click="startRecord" />
    </div>

    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

    <Card v-if="mode !== 'none'" class="block">
      <template #title>
        {{
          mode === 'record'
            ? 'Record payment'
            : mode === 'allocate'
              ? 'Allocate to an invoice'
              : 'Reverse payment'
        }}
      </template>
      <template #content>
        <form v-if="mode === 'record'" class="grid" @submit.prevent="save">
          <label>
            Received on
            <InputText v-model="form.receivedOn" type="date" :invalid="!!errors.receivedOn" />
            <small v-if="errors.receivedOn" class="error">{{ errors.receivedOn }}</small>
          </label>
          <label>
            Amount
            <InputText v-model="form.amount" inputmode="decimal" :invalid="!!errors.amount" />
            <small v-if="errors.amount" class="error">{{ errors.amount }}</small>
          </label>
          <label>
            Method
            <Select
              v-model="form.paymentMethod"
              :options="methodOptions"
              option-label="label"
              option-value="value"
            />
          </label>
          <label>
            Reference
            <InputText v-model="form.reference" />
          </label>
          <label>
            From
            <InputText v-model="form.payerName" />
          </label>
          <label>
            Settles invoice
            <Select
              v-model="form.invoiceId"
              :options="invoiceOptions"
              option-label="label"
              option-value="value"
              show-clear
              placeholder="None yet"
              :invalid="!!errors.invoiceId"
            />
            <small v-if="errors.invoiceId" class="error">{{ errors.invoiceId }}</small>
          </label>
          <div class="wide row">
            <Button type="submit" label="Record" :loading="busy" />
            <Button label="Cancel" text severity="secondary" @click="mode = 'none'" />
          </div>
        </form>

        <form v-if="mode === 'allocate'" class="grid" @submit.prevent="allocate">
          <label>
            Invoice
            <Select
              v-model="target.invoiceId"
              :options="invoiceOptions"
              option-label="label"
              option-value="value"
              :invalid="!!errors.invoiceId"
            />
            <small v-if="errors.invoiceId" class="error">{{ errors.invoiceId }}</small>
          </label>
          <label>
            Amount
            <InputText v-model="target.amount" inputmode="decimal" :invalid="!!errors.amount" />
            <small v-if="errors.amount" class="error">{{ errors.amount }}</small>
          </label>
          <div class="wide row">
            <Button type="submit" label="Allocate" :loading="busy" />
            <Button label="Cancel" text severity="secondary" @click="mode = 'none'" />
          </div>
        </form>

        <form v-if="mode === 'reverse'" class="grid" @submit.prevent="reverse">
          <label class="wide">
            Why
            <InputText
              v-model="target.reason"
              placeholder="Dishonoured"
              :invalid="!!errors.reason"
            />
            <small v-if="errors.reason" class="error">{{ errors.reason }}</small>
          </label>
          <p class="wide hint">
            The invoices it settled will be owing again. The payment stays on record.
          </p>
          <div class="wide row">
            <Button type="submit" label="Reverse" severity="danger" :loading="busy" />
            <Button label="Cancel" text severity="secondary" @click="mode = 'none'" />
          </div>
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
      <template #empty>No payments.</template>
      <Column field="receivedOn" header="Received" />
      <Column field="payerName" header="From" />
      <Column header="Method">
        <template #body="{ data }">{{ data.paymentMethod.toUpperCase() }}</template>
      </Column>
      <Column field="reference" header="Reference" />
      <Column header="Amount">
        <template #body="{ data }">{{ formatMoney(data.amount) }}</template>
      </Column>
      <Column header="Not allocated">
        <template #body="{ data }">{{ formatMoney(data.unallocated) }}</template>
      </Column>
      <Column header="">
        <template #body="{ data }">
          <Tag v-if="data.status === 'reversed'" value="Reversed" severity="secondary" />
          <template v-else-if="canRecord">
            <Button
              v-if="data.unallocated !== '0.00'"
              label="Allocate"
              text
              size="small"
              @click="startAllocate(data)"
            />
            <Button
              v-if="data.paymentMethod !== 'trust'"
              label="Reverse"
              text
              size="small"
              severity="danger"
              @click="startReverse(data)"
            />
          </template>
        </template>
      </Column>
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
.block {
  margin-bottom: 1rem;
}
.row {
  display: flex;
  gap: 0.5rem;
}
.grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.75rem;
}
.grid label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.wide {
  grid-column: 1 / -1;
}
.hint {
  color: var(--p-text-muted-color);
}
.error {
  color: var(--p-red-500);
}
</style>
