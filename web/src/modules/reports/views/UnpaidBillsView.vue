<script setup lang="ts">
import { onMounted, ref } from 'vue'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import ColumnGroup from 'primevue/columngroup'
import Row from 'primevue/row'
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
      <Column field="clientName" header="Client" />
      <Column
        v-for="band in AGE_BANDS"
        :key="band.key"
        :header="band.label"
        header-class="num"
        body-class="num"
      >
        <template #body="{ data }">{{ owed(data.totals[band.key]) }}</template>
      </Column>
      <Column header="Total owing" header-class="num" body-class="num">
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

      <ColumnGroup v-if="report?.clients.length" type="footer">
        <Row>
          <Column footer="Total" :colspan="2" />
          <Column
            v-for="band in AGE_BANDS"
            :key="band.key"
            :footer="owed(report.totals[band.key])"
            footer-class="num"
          />
          <Column :footer="formatMoney(report.totals.total)" footer-class="num" />
        </Row>
      </ColumnGroup>
    </DataTable>
  </ReportPage>
</template>
