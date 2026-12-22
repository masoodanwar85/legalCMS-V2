<script setup lang="ts">
import { computed } from 'vue'
import Button from 'primevue/button'
import Card from 'primevue/card'
import Column from 'primevue/column'
import DataTable from 'primevue/datatable'
import Message from 'primevue/message'
import Tag from 'primevue/tag'
import { useAuthStore } from '@/stores/auth'
import { formatMoney } from '@/modules/billing/api'
import { isDebit } from '@/modules/trust/api'
import { JOURNAL_LABELS, cashEffect, type Estate, type Journal } from '../api'
import type { FormSpec } from '../forms'
import { moneyForm, printForm, reverseForm } from '../estateForms'

/** The estate's money: where it stands, and every entry. Entries are reversed, never edited. */
const props = defineProps<{ estate: Estate }>()
const emit = defineEmits<{ form: [FormSpec] }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('estates.manage'))
const canApprove = computed(() => auth.can('estates.approve'))

const figures = computed(() => {
  const s = props.estate.summary
  return [
    ['Assets sold or handed over', s.assets],
    ['Income', s.income],
    ['Expenses', s.expenses],
    ['Debts paid', s.debtsPaid],
    ['Given to beneficiaries', s.distributions],
    ['In hand', s.cash],
    ['Debts still owed', s.debtsOwed],
    ['Held back', s.reserve],
    ['Available to beneficiaries', s.available],
  ] as const
})
const kindOf = (j: Journal) =>
  j.reversesId ? `Reversal: ${JOURNAL_LABELS[j.kind].toLowerCase()}` : JOURNAL_LABELS[j.kind]
</script>

<template>
  <Card>
    <template #title>Estate account</template>
    <template #content>
      <p class="hint">
        All the estate’s money, wherever it is held. It is not the firm’s trust account: money held
        in trust is receipted and paid on the matter’s trust ledger as well.
      </p>
      <Message v-if="isDebit(estate.summary.cash)" severity="warn">
        More has gone out than came in, because an entry was reversed. Put it right before anything
        else is paid.
      </Message>
      <dl>
        <div v-for="[label, value] in figures" :key="label">
          <dt>{{ label }}</dt>
          <dd :class="{ debit: isDebit(value) }">{{ formatMoney(value) }}</dd>
        </div>
      </dl>

      <div class="row">
        <Button
          v-if="canManage"
          label="Income"
          icon="pi pi-plus"
          text
          @click="emit('form', moneyForm(estate, 'income'))"
        />
        <Button
          v-if="canManage"
          label="Expense"
          icon="pi pi-plus"
          text
          @click="emit('form', moneyForm(estate, 'expense'))"
        />
        <Button
          label="Print for beneficiaries"
          icon="pi pi-print"
          text
          @click="emit('form', printForm(estate))"
        />
      </div>

      <DataTable :value="estate.journals" data-key="id" size="small" paginator :rows="20">
        <template #empty>No entries yet.</template>
        <Column field="journalNumber" header="No." />
        <Column field="journalDate" header="Date" />
        <Column header="Entry">
          <template #body="{ data }">
            {{ kindOf(data) }}
            <div class="hint">
              {{
                [data.counterpartyName, data.description, data.reference]
                  .filter(Boolean)
                  .join(' · ')
              }}
            </div>
          </template>
        </Column>
        <Column header="Cash">
          <template #body="{ data }">
            {{ formatMoney(cashEffect(data)) || `None (worth ${formatMoney(data.amount)})` }}
          </template>
        </Column>
        <Column field="postedByName" header="By" />
        <Column header="">
          <template #body="{ data }">
            <Tag v-if="data.status === 'reversed'" value="Reversed" severity="secondary" />
            <Button
              v-else-if="canApprove && !data.reversesId"
              label="Reverse"
              size="small"
              text
              severity="secondary"
              @click="emit('form', reverseForm(data))"
            />
          </template>
        </Column>
      </DataTable>
    </template>
  </Card>
</template>

<style scoped>
.hint {
  color: var(--p-text-muted-color);
  font-size: 0.875rem;
}
dl {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(11rem, 1fr));
  gap: 0.75rem;
}
dt {
  color: var(--p-text-muted-color);
  font-size: 0.875rem;
}
dd {
  margin: 0;
  font-weight: 600;
}
.debit {
  color: var(--p-red-500);
}
.row {
  display: flex;
}
</style>
