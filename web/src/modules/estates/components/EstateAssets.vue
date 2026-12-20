<script setup lang="ts">
import { computed } from 'vue'
import Button from 'primevue/button'
import Card from 'primevue/card'
import Column from 'primevue/column'
import DataTable from 'primevue/datatable'
import Tag from 'primevue/tag'
import { useAuthStore } from '@/stores/auth'
import { formatMoney, labelOf } from '@/modules/billing/api'
import type { Debt, Estate, EstateAsset } from '../api'
import type { FormSpec } from '../forms'
import {
  assetForm,
  debtForm,
  payDebtForm,
  removeForm,
  soldForm,
  transferForm,
  valueForm,
} from '../estateForms'

/** What the estate owns and what it owes. */
defineProps<{ estate: Estate }>()
const emit = defineEmits<{ form: [FormSpec] }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('estates.manage'))
const canApprove = computed(() => auth.can('estates.approve'))

const assets = (estate: Estate): EstateAsset[] => estate.assets
const debts = (estate: Estate): Debt[] => estate.liabilities
const nothingPaid = (debt: Debt) => debt.paid === '0.00'
</script>

<template>
  <Card>
    <template #title>Assets</template>
    <template #content>
      <DataTable :value="assets(estate)" data-key="id" size="small">
        <template #empty>No assets recorded.</template>
        <Column header="Asset">
          <template #body="{ data }">
            {{ data.description }}
            <div class="hint">
              {{ labelOf(data.kind) }}
              <template v-if="data.reference"> · {{ data.reference }}</template>
              <template v-if="data.ownershipNote"> · {{ data.ownershipNote }}</template>
            </div>
          </template>
        </Column>
        <Column header="Value">
          <template #body="{ data }">
            {{ formatMoney(data.value) || 'Not valued' }}
            <div v-for="v in data.valuations" :key="v.id" class="hint">
              {{ formatMoney(v.amount) }} at {{ v.valuedOn }}, {{ labelOf(v.basis).toLowerCase() }}:
              {{ v.source }}
            </div>
          </template>
        </Column>
        <Column header="">
          <template #body="{ data }">
            <Tag v-if="!data.inEstate" value="Outside the estate" severity="secondary" />
            <Tag
              v-else-if="data.status !== 'held'"
              :value="`${data.status === 'realised' ? 'Sold or collected' : 'Handed over'}: ${formatMoney(data.outcome)}`"
              severity="success"
            />
          </template>
        </Column>
        <Column v-if="canManage" header="">
          <template #body="{ data }">
            <div class="row">
              <template v-if="data.inEstate && data.status === 'held'">
                <Button
                  label="Sold or collected"
                  size="small"
                  text
                  @click="emit('form', soldForm(estate, data))"
                />
                <Button
                  v-if="canApprove"
                  label="Hand over"
                  size="small"
                  text
                  @click="emit('form', transferForm(estate, data))"
                />
              </template>
              <Button label="Value" size="small" text @click="emit('form', valueForm(data))" />
              <Button
                label="Change"
                size="small"
                text
                severity="secondary"
                @click="emit('form', assetForm(estate, data))"
              />
              <Button
                v-if="data.status === 'held'"
                icon="pi pi-trash"
                size="small"
                text
                severity="secondary"
                :aria-label="`Remove ${data.description}`"
                @click="emit('form', removeForm('estate-assets', data.id, data.description))"
              />
            </div>
          </template>
        </Column>
      </DataTable>
      <Button
        v-if="canManage"
        label="Add an asset"
        icon="pi pi-plus"
        text
        @click="emit('form', assetForm(estate))"
      />
    </template>
  </Card>

  <Card>
    <template #title>Debts and claims</template>
    <template #content>
      <DataTable :value="debts(estate)" data-key="id" size="small">
        <template #empty>No debts recorded.</template>
        <Column header="Owed to">
          <template #body="{ data }">
            {{ data.creditorName }}
            <div class="hint">
              {{ data.description }}<template v-if="data.note"> · {{ data.note }}</template>
            </div>
          </template>
        </Column>
        <Column header="Amount">
          <template #body="{ data }">{{ formatMoney(data.amount) }}</template>
        </Column>
        <Column header="Outstanding">
          <template #body="{ data }">{{ formatMoney(data.outstanding) }}</template>
        </Column>
        <Column header="Status">
          <template #body="{ data }">
            <Tag
              :value="labelOf(data.status)"
              :severity="data.status === 'accepted' ? 'info' : 'secondary'"
            />
          </template>
        </Column>
        <Column v-if="canManage" header="">
          <template #body="{ data }">
            <div class="row">
              <Button
                v-if="data.outstanding !== '0.00'"
                label="Pay"
                size="small"
                text
                @click="emit('form', payDebtForm(estate, data))"
              />
              <Button
                label="Change"
                size="small"
                text
                severity="secondary"
                @click="emit('form', debtForm(estate, data))"
              />
              <Button
                v-if="nothingPaid(data)"
                icon="pi pi-trash"
                size="small"
                text
                severity="secondary"
                :aria-label="`Remove the debt to ${data.creditorName}`"
                @click="
                  emit(
                    'form',
                    removeForm('estate-liabilities', data.id, `the debt to ${data.creditorName}`),
                  )
                "
              />
            </div>
          </template>
        </Column>
      </DataTable>
      <Button
        v-if="canManage"
        label="Add a debt"
        icon="pi pi-plus"
        text
        @click="emit('form', debtForm(estate))"
      />
    </template>
  </Card>
</template>

<style scoped>
.hint {
  color: var(--p-text-muted-color);
  font-size: 0.875rem;
}
.row {
  display: flex;
  flex-wrap: wrap;
}
</style>
