<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import DataTable from 'primevue/datatable'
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
  createReconciliation,
  formatMoney,
  lastMonthEnd,
  listAccounts,
  listReconciliations,
  reviewReconciliation,
  trustDeadlines,
  trustPosition,
  type TrustAccount,
  type TrustDeadlines,
  type TrustPosition,
  type TrustReconciliation,
} from '../api'

/**
 * Monthly reconciliation of a trust account: the bank statement, adjusted
 * for deposits not yet credited and payments not yet presented, against the
 * cash book and the total of the ledgers. It balances only when all three
 * agree and no ledger is in debit. Someone other than the preparer reviews it.
 */
const auth = useAuthStore()
const canReconcile = computed(() => auth.can('trust.reconcile'))

const accounts = ref<TrustAccount[]>([])
const accountId = ref<number | null>(null)
const rows = ref<TrustReconciliation[]>([])
const deadlines = ref<TrustDeadlines | null>(null)
const loading = ref(false)
const failure = ref<string | null>(null)
const preparing = ref(false)
const position = ref<TrustPosition | null>(null)
const busy = ref(false)
const errors = ref<Record<string, string>>({})
const form = reactive({
  periodEnd: lastMonthEnd(),
  statementBalance: '',
  outstandingDeposits: '',
  unpresentedPayments: '',
  otherAdjustments: '',
  adjustmentsNote: '',
})

const accountOptions = computed(() =>
  accounts.value.map((a) => ({
    label: `${a.accountName} (${a.bsb} ${a.accountNumber})`,
    value: a.id,
  })),
)

const outstanding = computed(
  () =>
    deadlines.value?.reconciliations.filter(
      (d) => !accountId.value || d.trustAccountId === accountId.value,
    ) ?? [],
)

async function load() {
  loading.value = true
  failure.value = null
  try {
    rows.value = await listReconciliations(accountId.value ?? undefined)
    deadlines.value = await trustDeadlines()
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

onMounted(async () => {
  try {
    accounts.value = await listAccounts()
    accountId.value = accounts.value.find((a) => a.status === 'open')?.id ?? null
  } catch (e) {
    failure.value = messageOf(e)
  }
  await load()
})

async function preview() {
  errors.value = {}
  position.value = null
  if (!accountId.value || !form.periodEnd) return
  try {
    position.value = await trustPosition(accountId.value, form.periodEnd)
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (!Object.keys(errors.value).length) failure.value = messageOf(e)
  }
}

async function startPrepare(periodEnd = lastMonthEnd()) {
  Object.assign(form, {
    periodEnd,
    statementBalance: '',
    outstandingDeposits: '',
    unpresentedPayments: '',
    otherAdjustments: '',
    adjustmentsNote: '',
  })
  preparing.value = true
  await preview()
}

async function attempt(work: () => Promise<unknown>) {
  busy.value = true
  errors.value = {}
  try {
    await work()
    preparing.value = false
    await load()
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (isStale(e)) {
      failure.value = 'This reconciliation changed since you opened it. The list has been reloaded.'
      await load()
    } else if (!Object.keys(errors.value).length) {
      failure.value = messageOf(e)
    }
  } finally {
    busy.value = false
  }
}

const opt = (value: string) => value || undefined
const save = () =>
  attempt(() =>
    createReconciliation({
      trustAccountId: accountId.value ?? 0,
      periodEnd: form.periodEnd,
      statementBalance: form.statementBalance,
      outstandingDeposits: opt(form.outstandingDeposits),
      unpresentedPayments: opt(form.unpresentedPayments),
      otherAdjustments: opt(form.otherAdjustments),
      adjustmentsNote: opt(form.adjustmentsNote),
    }),
  )
const review = (row: TrustReconciliation) =>
  attempt(() => reviewReconciliation(row.id, row.version))
</script>

<template>
  <div class="page">
    <div class="head">
      <h1>Trust reconciliations</h1>
      <div class="row">
        <Select
          v-model="accountId"
          :options="accountOptions"
          option-label="label"
          option-value="value"
          placeholder="Choose an account"
          @change="load"
        />
        <Button
          v-if="canReconcile && accountId"
          label="Reconcile a month"
          icon="pi pi-plus"
          @click="startPrepare()"
        />
      </div>
    </div>

    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

    <Message v-if="deadlines && !deadlines.holidaysRecorded" severity="warn">
      No holidays are listed for {{ deadlines.today.slice(0, 4) }}, so due dates count weekends
      only. Add them under Setup, Trust accounts.
    </Message>

    <Card v-if="outstanding.length" class="block">
      <template #title>Still to reconcile</template>
      <template #content>
        <DataTable
          :value="outstanding"
          size="small"
          paginator
          :rows="5"
          :always-show-paginator="false"
        >
          <Column field="accountName" header="Account" />
          <Column field="periodEnd" header="Month ending" />
          <Column field="dueOn" header="Due" />
          <Column header="">
            <template #body="{ data }">
              <Tag v-if="data.overdue" value="Overdue" severity="danger" />
              <Button
                v-if="canReconcile && accountId"
                label="Reconcile"
                text
                size="small"
                @click="startPrepare(data.periodEnd)"
              />
            </template>
          </Column>
        </DataTable>
      </template>
    </Card>

    <Card v-if="preparing" class="block">
      <template #title>Reconcile a month</template>
      <template #content>
        <form class="grid" @submit.prevent="save">
          <label>
            Month ending
            <InputText
              v-model="form.periodEnd"
              type="date"
              :invalid="!!errors.periodEnd"
              @change="preview"
            />
            <small v-if="errors.periodEnd" class="error">{{ errors.periodEnd }}</small>
          </label>
          <div v-if="position" class="figures">
            <span>Cash book {{ formatMoney(position.cashBookBalance) }}</span>
            <span>Ledgers {{ formatMoney(position.ledgerTrialBalance) }}</span>
            <Tag
              v-if="position.ledgersInDebit"
              :value="`${position.ledgersInDebit} in debit`"
              severity="danger"
            />
          </div>
          <label>
            Bank statement balance
            <InputText
              v-model="form.statementBalance"
              inputmode="decimal"
              :invalid="!!errors.statementBalance"
            />
            <small v-if="errors.statementBalance" class="error">{{
              errors.statementBalance
            }}</small>
          </label>
          <label>
            Deposits not yet on the statement
            <InputText
              v-model="form.outstandingDeposits"
              inputmode="decimal"
              :invalid="!!errors.outstandingDeposits"
            />
            <small v-if="errors.outstandingDeposits" class="error">
              {{ errors.outstandingDeposits }}
            </small>
          </label>
          <label>
            Payments not yet presented
            <InputText
              v-model="form.unpresentedPayments"
              inputmode="decimal"
              :invalid="!!errors.unpresentedPayments"
            />
            <small v-if="errors.unpresentedPayments" class="error">
              {{ errors.unpresentedPayments }}
            </small>
          </label>
          <label>
            Other adjustment (+ or −)
            <InputText
              v-model="form.otherAdjustments"
              inputmode="decimal"
              :invalid="!!errors.otherAdjustments"
            />
          </label>
          <label class="wide">
            Explain any other adjustment
            <InputText v-model="form.adjustmentsNote" :invalid="!!errors.adjustmentsNote" />
            <small v-if="errors.adjustmentsNote" class="error">{{ errors.adjustmentsNote }}</small>
          </label>
          <div class="wide row">
            <Button type="submit" label="Save reconciliation" :loading="busy" />
            <Button label="Cancel" text severity="secondary" @click="preparing = false" />
          </div>
        </form>
      </template>
    </Card>

    <DataTable :value="rows" :loading="loading" data-key="id">
      <template #empty>No reconciliations.</template>
      <Column field="periodEnd" header="Month ending" />
      <Column header="Bank (adjusted)">
        <template #body="{ data }">{{ formatMoney(data.adjustedBankBalance) }}</template>
      </Column>
      <Column header="Cash book">
        <template #body="{ data }">{{ formatMoney(data.cashBookBalance) }}</template>
      </Column>
      <Column header="Ledgers">
        <template #body="{ data }">{{ formatMoney(data.ledgerTrialBalance) }}</template>
      </Column>
      <Column header="">
        <template #body="{ data }">
          <Tag v-if="data.balanced" value="Balanced" severity="success" />
          <Tag v-else value="Does not balance" severity="danger" />
          <Tag
            v-if="data.preparedLate"
            :value="`Late, due ${data.dueOn}`"
            severity="warn"
            class="late"
          />
        </template>
      </Column>
      <Column field="preparedByName" header="Prepared by" />
      <Column header="Reviewed">
        <template #body="{ data }">
          <span v-if="data.reviewedAt">{{ data.reviewedByName }}</span>
          <Button
            v-else-if="canReconcile && data.preparedByUserId !== auth.user?.id"
            label="Mark reviewed"
            text
            size="small"
            @click="review(data)"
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
  gap: 1rem;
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
.figures {
  display: flex;
  gap: 1rem;
  align-items: center;
  align-self: end;
}
.wide {
  grid-column: 1 / -1;
}
.error {
  color: var(--p-red-500);
}
.late {
  margin-left: 0.5rem;
}
</style>
