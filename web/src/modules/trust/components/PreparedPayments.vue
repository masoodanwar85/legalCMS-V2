<script setup lang="ts">
import { ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import Button from 'primevue/button'
import Card from 'primevue/card'
import Column from 'primevue/column'
import DataTable from 'primevue/datatable'
import InputText from 'primevue/inputtext'
import Message from 'primevue/message'
import Tag from 'primevue/tag'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import {
  authorisePayment,
  formatMoney,
  listPayments,
  rejectPayment,
  sydneyToday,
  trustSettings,
  type TrustPayment,
} from '../api'

/**
 * Payments out of trust waiting for a second person: one ledger's, or every
 * ledger's. Whoever prepared a payment can withdraw it but not authorise it,
 * unless the firm lets one person do both.
 */
const props = defineProps<{ ledgerId?: number }>()
const emit = defineEmits<{ posted: [] }>()

const auth = useAuthStore()
const rows = ref<TrustPayment[]>([])
const failure = ref<string | null>(null)
const busy = ref(false)
const soleAuthoriser = ref(false)
const rejecting = ref<TrustPayment | null>(null)
const reason = ref('')

const isMine = (payment: TrustPayment) => payment.preparedByUserId === auth.user?.id

async function load() {
  try {
    // The server's largest page: a firm with more than this waiting sees the newest.
    soleAuthoriser.value = (await trustSettings()).soleAuthoriser
    rows.value = (await listPayments({ status: 'pending', ledgerId: props.ledgerId }, 1, 100)).items
  } catch (e) {
    failure.value = messageOf(e)
  }
}

watch(() => props.ledgerId, load, { immediate: true })
defineExpose({ load })

async function attempt(work: () => Promise<unknown>) {
  busy.value = true
  failure.value = null
  try {
    await work()
    rejecting.value = null
    emit('posted')
  } catch (e) {
    failure.value = isStale(e)
      ? 'This payment changed since you opened it. The list has been reloaded.'
      : Object.values(fieldErrorsOf(e))[0] || messageOf(e)
  } finally {
    await load()
    busy.value = false
  }
}

const authorise = (payment: TrustPayment) =>
  attempt(() => authorisePayment(payment.id, payment.version))

function startReject(payment: TrustPayment) {
  reason.value = ''
  rejecting.value = payment
}

const reject = (payment: TrustPayment) =>
  attempt(() => rejectPayment(payment.id, reason.value, payment.version))
</script>

<template>
  <Card v-if="rows.length || failure" class="block">
    <template #title>Payments waiting to be authorised</template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <form v-if="rejecting" class="row" @submit.prevent="reject(rejecting)">
        <label>
          Why is the {{ formatMoney(rejecting.amount) }} payment to {{ rejecting.payeeName }} not
          going ahead?
          <InputText v-model="reason" />
        </label>
        <Button type="submit" label="Reject payment" severity="danger" :loading="busy" />
        <Button label="Cancel" text severity="secondary" @click="rejecting = null" />
      </form>

      <DataTable :value="rows" data-key="id" size="small">
        <Column v-if="!ledgerId" header="Ledger">
          <template #body="{ data }">
            <RouterLink :to="{ name: 'trust-ledger', params: { id: data.ledgerId } }">
              {{ data.ledgerNumber }}: {{ data.personName }}
            </RouterLink>
          </template>
        </Column>
        <Column field="paidOn" header="Date" />
        <Column header="Record by">
          <template #body="{ data }">
            <Tag
              v-if="data.recordBy < sydneyToday()"
              :value="`${data.recordBy} (passed)`"
              severity="danger"
            />
            <template v-else>{{ data.recordBy }}</template>
          </template>
        </Column>
        <Column field="payeeName" header="To" />
        <Column field="reference" header="Reference" />
        <Column field="purpose" header="Purpose" />
        <Column header="Amount">
          <template #body="{ data }">{{ formatMoney(data.amount) }}</template>
        </Column>
        <Column field="preparedByName" header="Prepared by" />
        <Column v-if="auth.can('trust.withdraw')" header="">
          <template #body="{ data }">
            <Button
              v-if="soleAuthoriser || !isMine(data)"
              label="Authorise"
              size="small"
              :disabled="busy"
              @click="authorise(data)"
            />
            <Button
              :label="isMine(data) ? 'Withdraw' : 'Reject'"
              text
              size="small"
              severity="danger"
              :disabled="busy"
              @click="startReject(data)"
            />
          </template>
        </Column>
      </DataTable>
    </template>
  </Card>
</template>

<style scoped>
.block {
  margin-bottom: 1rem;
}
.row {
  display: flex;
  gap: 0.5rem;
  align-items: flex-end;
  margin-bottom: 0.75rem;
}
.row label {
  display: flex;
  flex: 1;
  flex-direction: column;
  gap: 0.25rem;
}
</style>
