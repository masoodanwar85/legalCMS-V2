<script setup lang="ts">
import { computed } from 'vue'
import Button from 'primevue/button'
import Card from 'primevue/card'
import Column from 'primevue/column'
import DataTable from 'primevue/datatable'
import Tag from 'primevue/tag'
import { useAuthStore } from '@/stores/auth'
import { formatMoney, labelOf } from '@/modules/billing/api'
import type { Estate } from '../api'
import type { FormSpec } from '../forms'
import {
  approvePlanForm,
  discardPlanForm,
  entitlementForm,
  payLineForm,
  planForm,
  removeForm,
  verifyForm,
} from '../estateForms'

/** Who is entitled to what, and the plans to pay them. */
defineProps<{ estate: Estate }>()
const emit = defineEmits<{ form: [FormSpec] }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('estates.manage'))
const canApprove = computed(() => auth.can('estates.approve'))
</script>

<template>
  <Card>
    <template #title>Beneficiaries</template>
    <template #content>
      <DataTable :value="estate.entitlements" data-key="id" size="small">
        <template #empty>No beneficiaries recorded.</template>
        <Column field="beneficiaryName" header="Beneficiary" />
        <Column header="Entitled to">
          <template #body="{ data }">
            {{ data.entitlement }}
            <div class="hint">{{ labelOf(data.basis) }} · {{ data.sourceNote }}</div>
          </template>
        </Column>
        <Column header="Checked">
          <template #body="{ data }">
            <template v-if="data.verifiedAt">{{ data.verifiedByName }}</template>
            <Tag v-else value="Not checked" severity="warn" />
          </template>
        </Column>
        <Column header="">
          <template #body="{ data }">
            <div class="row">
              <Button
                v-if="canApprove && !data.verifiedAt"
                label="Check"
                size="small"
                text
                @click="emit('form', verifyForm(data))"
              />
              <Button
                v-if="canManage"
                label="Change"
                size="small"
                text
                severity="secondary"
                @click="emit('form', entitlementForm(estate, data))"
              />
              <Button
                v-if="canManage"
                icon="pi pi-trash"
                size="small"
                text
                severity="secondary"
                :aria-label="`Remove ${data.beneficiaryName}`"
                @click="
                  emit('form', removeForm('estate-entitlements', data.id, data.beneficiaryName))
                "
              />
            </div>
          </template>
        </Column>
      </DataTable>
      <Button
        v-if="canManage"
        label="Add a beneficiary"
        icon="pi pi-plus"
        text
        @click="emit('form', entitlementForm(estate))"
      />
    </template>
  </Card>

  <Card>
    <template #title>Distribution plans</template>
    <template #content>
      <p v-if="!estate.plans.length" class="hint">
        Nothing can be paid to a beneficiary until a plan is approved.
      </p>
      <section v-for="plan in estate.plans" :key="plan.id" class="plan">
        <strong>{{ plan.planNumber }}. {{ plan.title }}</strong>
        <Tag
          :value="labelOf(plan.status)"
          :severity="
            plan.status === 'approved' ? 'success' : plan.status === 'draft' ? 'info' : 'secondary'
          "
        />
        <div class="hint">
          <template v-if="plan.approvedOn">
            Approved {{ plan.approvedOn }} by {{ plan.approvedByName }}. {{ plan.approvalNote }}
          </template>
          <template v-if="plan.reserveReason">
            Holds back {{ formatMoney(plan.reserveAmount) }}: {{ plan.reserveReason }}.
          </template>
        </div>
        <table>
          <thead>
            <tr>
              <th>Beneficiary</th>
              <th class="money">Amount</th>
              <th class="money">Paid</th>
              <th class="money">Left</th>
              <th><span class="sr">Actions</span></th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="line in plan.lines" :key="line.id">
              <td>{{ line.beneficiaryName }}</td>
              <td class="money">{{ formatMoney(line.amount) }}</td>
              <td class="money">{{ formatMoney(line.paid) }}</td>
              <td class="money">{{ formatMoney(line.remaining) }}</td>
              <td>
                <Button
                  v-if="canManage && plan.status === 'approved' && line.remaining !== '0.00'"
                  label="Pay"
                  size="small"
                  text
                  @click="emit('form', payLineForm(estate, line))"
                />
              </td>
            </tr>
            <tr>
              <th>Total</th>
              <th class="money">{{ formatMoney(plan.total) }}</th>
              <td colspan="3"></td>
            </tr>
          </tbody>
        </table>
        <div v-if="plan.status === 'draft'" class="row">
          <Button
            v-if="canApprove"
            label="Approve"
            size="small"
            @click="emit('form', approvePlanForm(estate, plan))"
          />
          <template v-if="canManage">
            <Button
              label="Change"
              size="small"
              text
              severity="secondary"
              @click="emit('form', planForm(estate, plan))"
            />
            <Button
              label="Discard"
              size="small"
              text
              severity="secondary"
              @click="emit('form', discardPlanForm(plan))"
            />
          </template>
        </div>
      </section>
      <Button
        v-if="canManage && estate.entitlements.length"
        label="New plan"
        icon="pi pi-plus"
        text
        @click="emit('form', planForm(estate))"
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
  gap: 0.25rem;
}
.plan {
  padding: 0.5rem 0;
  border-bottom: 1px solid var(--p-content-border-color);
}
.plan strong {
  margin-right: 0.5rem;
}
table {
  width: 100%;
  border-collapse: collapse;
  margin: 0.5rem 0;
}
th,
td {
  text-align: left;
  padding: 0.25rem 0.5rem;
}
.money {
  text-align: right;
}
.sr {
  position: absolute;
  width: 1px;
  height: 1px;
  overflow: hidden;
  clip-path: inset(50%);
}
</style>
