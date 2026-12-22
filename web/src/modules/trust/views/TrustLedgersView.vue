<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import DataTable, { type DataTablePageEvent } from 'primevue/datatable'
import Column from 'primevue/column'
import Select from 'primevue/select'
import Checkbox from 'primevue/checkbox'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { messageOf } from '@/modules/admin/errors'
import {
  formatMoney,
  isDebit,
  listAccounts,
  listLedgers,
  type TrustAccount,
  type TrustLedger,
} from '../api'

/**
 * Every trust ledger the user may see, with what it holds now. A ledger in
 * debit is a breach to fix at once (Uniform Law s 148), so it can be listed
 * on its own. Ledgers are opened from the matter.
 */
const route = useRoute()
const rows = ref<TrustLedger[]>([])
const accounts = ref<TrustAccount[]>([])
const loading = ref(false)
const failure = ref<string | null>(null)
const total = ref(0)
const page = ref(1)
const perPage = ref(25)
const filters = reactive({
  trustAccountId: null as number | null,
  status: 'open' as string | null,
  nonZero: false,
  // The dashboard's warning links here with ?inDebit=1.
  inDebit: route.query.inDebit === '1',
})

const accountOptions = computed(() =>
  accounts.value.map((a) => ({ label: a.accountName, value: a.id })),
)
const statusOptions = [
  { label: 'Open', value: 'open' },
  { label: 'Closed', value: 'closed' },
]

async function load() {
  loading.value = true
  failure.value = null
  try {
    const result = await listLedgers(
      {
        trustAccountId: filters.trustAccountId ?? undefined,
        status: filters.status ?? undefined,
        nonZero: filters.nonZero,
        inDebit: filters.inDebit,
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
      <h1>Trust ledgers</h1>
    </div>

    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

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
        v-model="filters.status"
        :options="statusOptions"
        option-label="label"
        option-value="value"
        show-clear
        placeholder="Open and closed"
        @change="refilter"
      />
      <label class="check">
        <Checkbox v-model="filters.nonZero" binary @change="refilter" />
        Holding money
      </label>
      <label class="check">
        <Checkbox v-model="filters.inDebit" binary @change="refilter" />
        In debit
      </label>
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
      <template #empty>No trust ledgers.</template>
      <Column header="Ledger">
        <template #body="{ data }">
          <RouterLink :to="{ name: 'trust-ledger', params: { id: data.id } }">
            {{ data.ledgerNumber }}
          </RouterLink>
        </template>
      </Column>
      <Column field="personName" header="Held for" />
      <Column header="Matter">
        <template #body="{ data }">
          <RouterLink :to="{ name: 'matter', params: { id: data.matterId } }">
            {{ data.matterNumber }}
          </RouterLink>
          {{ data.matterTitle }}
        </template>
      </Column>
      <Column field="accountName" header="Account" />
      <Column header="Balance">
        <template #body="{ data }">
          <span :class="{ debit: isDebit(data.balance) }">{{ formatMoney(data.balance) }}</span>
        </template>
      </Column>
      <Column header="">
        <template #body="{ data }">
          <Tag v-if="isDebit(data.balance)" value="In debit" severity="danger" />
          <Tag v-else-if="data.status === 'closed'" value="Closed" severity="secondary" />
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
.check {
  display: flex;
  gap: 0.4rem;
  align-items: center;
}
.debit {
  color: var(--p-red-500);
  font-weight: 600;
}
</style>
