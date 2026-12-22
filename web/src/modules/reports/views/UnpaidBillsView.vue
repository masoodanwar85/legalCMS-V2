<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import { messageOf } from '@/modules/admin/errors'
import { formatMoney } from '@/modules/billing/api'
import ReportPage from '../components/ReportPage.vue'
import { AGE_BANDS, downloadUnpaidBills, unpaidBills, type UnpaidBills } from '../api'

/** What clients owe on issued invoices, by how long it is past due. A client opens to its bills. */
const report = ref<UnpaidBills | null>(null)
const failure = ref<string | null>(null)
const loading = ref(true)
const expanded = ref({})

onMounted(async () => {
  try {
    report.value = await unpaidBills()
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
})

// Footers on the columns, not a ColumnGroup: one that appears after loading makes
// DataTable draw every column twice.
const totals = computed(() => (report.value?.clients.length ? report.value.totals : undefined))

/** A dash for nothing, so the amounts stand out. */
const owed = (amount: string) => (Number(amount) ? formatMoney(amount) : '–')
</script>

<template>
  <ReportPage
    title="Unpaid bills by age"
    covers="Issued invoices still owing, by days past the due date. Amounts include GST. Only matters you can see are counted."
    :failure="failure"
    :download="downloadUnpaidBills"
    :not-ready="!report"
  >
    <DataTable
      v-if="!failure"
      v-model:expanded-rows="expanded"
      :value="report?.clients ?? []"
      :loading="loading"
      :data-key="(row) => `${row.clientId}|${row.clientName}`"
    >
      <template #empty>{{ loading ? 'Loading…' : 'Nothing is owing.' }}</template>
      <Column expander style="width: 3rem" />
      <Column field="clientName" header="Client" :footer="totals && 'Total'" />
      <Column
        v-for="band in AGE_BANDS"
        :key="band.key"
        :header="band.label"
        :footer="totals && owed(totals[band.key])"
        header-class="num"
        body-class="num"
        footer-class="num"
      >
        <template #body="{ data }">{{ owed(data.totals[band.key]) }}</template>
      </Column>
      <Column
        header="Total owing"
        :footer="totals && formatMoney(totals.total)"
        header-class="num"
        body-class="num"
        footer-class="num"
      >
        <template #body="{ data }">
          <strong>{{ formatMoney(data.totals.total) }}</strong>
        </template>
      </Column>

      <template #expansion="{ data }">
        <DataTable :value="data.invoices" data-key="id" size="small">
          <Column header="Invoice">
            <template #body="{ data: bill }">
              <RouterLink :to="{ name: 'invoice', params: { id: bill.id } }">
                {{ bill.invoiceNumber }}
              </RouterLink>
            </template>
          </Column>
          <Column header="Matter">
            <template #body="{ data: bill }">
              {{ bill.matterNumber }} {{ bill.matterTitle }}
            </template>
          </Column>
          <Column field="issuedOn" header="Issued" />
          <Column field="dueOn" header="Due" />
          <Column field="daysOverdue" header="Days overdue" header-class="num" body-class="num" />
          <Column header="Invoice total" header-class="num" body-class="num">
            <template #body="{ data: bill }">{{ formatMoney(bill.total) }}</template>
          </Column>
          <Column header="Owing" header-class="num" body-class="num">
            <template #body="{ data: bill }">{{ formatMoney(bill.outstanding) }}</template>
          </Column>
        </DataTable>
      </template>
    </DataTable>
  </ReportPage>
</template>
