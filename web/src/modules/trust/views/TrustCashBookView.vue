<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import DataTable, { type DataTablePageEvent } from 'primevue/datatable'
import Column from 'primevue/column'
import Select from 'primevue/select'
import InputText from 'primevue/inputtext'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { messageOf } from '@/modules/admin/errors'
import {
  formatMoney,
  labelOf,
  listAccounts,
  listTransactions,
  type TrustAccount,
  type TrustTransaction,
} from '../api'
import PreparedPayments from '../components/PreparedPayments.vue'

/**
 * The trust cash books: receipts, payments and transfers in the order they
 * were numbered. Nothing here is edited or deleted; a mistake is put right
 * by a reversal on the ledger's page, which shows here as its own line.
 * Payments waiting for a second person are listed above, not in the book.
 */
const rows = ref<TrustTransaction[]>([])
const accounts = ref<TrustAccount[]>([])
const loading = ref(false)
const failure = ref<string | null>(null)
const total = ref(0)
const page = ref(1)
const perPage = ref(25)
const filters = reactive({
  trustAccountId: null as number | null,
  kind: 'receipt' as string | null,
  from: '',
  to: '',
})

const accountOptions = computed(() =>
  accounts.value.map((a) => ({ label: a.accountName, value: a.id })),
)
const kindOptions = [
  { label: 'Receipts', value: 'receipt' },
  { label: 'Payments', value: 'payment' },
  { label: 'Transfers', value: 'transfer' },
]

async function load() {
  loading.value = true
  failure.value = null
  try {
    const result = await listTransactions(
      {
        trustAccountId: filters.trustAccountId ?? undefined,
        kind: filters.kind ?? undefined,
        from: filters.from || undefined,
        to: filters.to || undefined,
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

onMounted(async () => {
  try {
    accounts.value = await listAccounts()
  } catch (e) {
    failure.value = messageOf(e)
  }
  await load()
})

function refilter() {
  page.value = 1
  load()
}

function onPage(event: DataTablePageEvent) {
  page.value = event.page + 1
  perPage.value = event.rows
  load()
}
</script>

<template>
  <div class="page">
    <div class="head">
      <h1>Trust cash book</h1>
    </div>

    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

    <PreparedPayments @posted="load" />

    <div class="filters">
      <Select
        v-model="filters.trustAccountId"
        :options="accountOptions"
        option-label="label"
        option-value="value"
        show-clear
        placeholder="All accounts"
        @change="refilter"
      />
      <Select
        v-model="filters.kind"
        :options="kindOptions"
        option-label="label"
        option-value="value"
        show-clear
        placeholder="Everything"
        @change="refilter"
      />
      <InputText v-model="filters.from" type="date" @change="refilter" />
      <InputText v-model="filters.to" type="date" @change="refilter" />
    </div>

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
      <template #empty>Nothing recorded.</template>
      <Column header="No.">
        <template #body="{ data }"
          >{{ labelOf(data.kind).charAt(0) }}{{ data.transactionNumber }}</template
        >
      </Column>
      <Column field="transactionDate" header="Date" />
      <Column header="Kind">
        <template #body="{ data }">{{ labelOf(data.kind) }}</template>
      </Column>
      <Column header="From or to">
        <template #body="{ data }">{{ data.counterpartyName }}</template>
      </Column>
      <Column header="Form">
        <template #body="{ data }">{{
          data.paymentForm ? labelOf(data.paymentForm) : ''
        }}</template>
      </Column>
      <Column field="counterpartyReference" header="Reference" />
      <Column field="purpose" header="Purpose" />
      <Column header="Amount">
        <template #body="{ data }">{{ formatMoney(data.amount) }}</template>
      </Column>
      <Column header="">
        <template #body="{ data }">
          <Tag v-if="data.reversesId" value="Reversal" severity="warn" />
          <Tag v-else-if="data.status === 'reversed'" value="Reversed" severity="secondary" />
          <Tag
            v-if="data.recordedLate"
            :value="`Recorded late, ${data.recordedOn}`"
            :title="`Should have been recorded by ${data.recordBy}`"
            severity="danger"
          />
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
.filters {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  margin-bottom: 1rem;
  flex-wrap: wrap;
}
</style>
