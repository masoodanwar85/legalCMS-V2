<script setup lang="ts">
import { onMounted, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import DataTable, { type DataTablePageEvent, type DataTableRowClickEvent } from 'primevue/datatable'
import Column from 'primevue/column'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { messageOf } from '@/modules/admin/errors'
import { formatMoney, labelOf, listInvoices, type Invoice } from '../api'

/** The firm's invoices on the matters this user can see: drafts, issued, or still owing. */
const router = useRouter()

const rows = ref<Invoice[]>([])
const loading = ref(false)
const failure = ref<string | null>(null)
const total = ref(0)
const page = ref(1)
const perPage = ref(25)
const show = ref<'all' | 'draft' | 'issued' | 'unpaid'>('unpaid')

const showOptions = [
  { label: 'Owing', value: 'unpaid' },
  { label: 'Issued', value: 'issued' },
  { label: 'Drafts', value: 'draft' },
  { label: 'All', value: 'all' },
]

async function load() {
  loading.value = true
  failure.value = null
  try {
    const result = await listInvoices(
      {
        status: show.value === 'draft' || show.value === 'issued' ? show.value : '',
        unpaid: show.value === 'unpaid',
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

onMounted(load)
watch(show, () => {
  page.value = 1
  load()
})

function onPage(event: DataTablePageEvent) {
  page.value = event.page + 1
  perPage.value = event.rows
  load()
}

const open = (event: DataTableRowClickEvent) =>
  router.push({ name: 'invoice', params: { id: (event.data as Invoice).id } })
</script>

<template>
  <div class="page">
    <div class="head">
      <h1>Invoices</h1>
      <Select v-model="show" :options="showOptions" option-label="label" option-value="value" />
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
      <template #empty>No invoices.</template>
      <Column header="Number">
        <template #body="{ data }">{{ data.invoiceNumber || 'Draft' }}</template>
      </Column>
      <Column header="Matter">
        <template #body="{ data }">{{ data.matterNumber }} {{ data.matterTitle }}</template>
      </Column>
      <Column field="billToName" header="To" />
      <Column field="issuedOn" header="Issued" />
      <Column field="dueOn" header="Due" />
      <Column header="Total">
        <template #body="{ data }">{{ formatMoney(data.total) }}</template>
      </Column>
      <Column header="Owing">
        <template #body="{ data }">
          <span v-if="data.status === 'issued'">{{ formatMoney(data.outstanding) }}</span>
        </template>
      </Column>
      <Column header="">
        <template #body="{ data }">
          <Tag
            :value="labelOf(data.status)"
            :severity="data.status === 'issued' ? 'success' : 'info'"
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
.clickable :deep(tr) {
  cursor: pointer;
}
</style>
