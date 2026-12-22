<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import Button from 'primevue/button'
import Column from 'primevue/column'
import DataTable from 'primevue/datatable'
import Dialog from 'primevue/dialog'
import Message from 'primevue/message'
import { messageOf } from '@/modules/admin/errors'
import {
  chargeInvoice,
  chosenCharges,
  createInvoice,
  formatMinutes,
  formatMoney,
  unbilledWork,
  type Disbursement,
  type Invoice,
  type TimeEntry,
} from '../api'

/**
 * Choose which of a matter's unbilled work goes on a bill: a new draft, or
 * one already started. Everything starts ticked, since billing it all is the
 * usual case. No total is shown while choosing: the server does the sums,
 * and the draft shows them.
 */
const props = defineProps<{ matterId: number; invoiceId?: number }>()
const visible = defineModel<boolean>('visible', { required: true })
const emit = defineEmits<{ done: [invoice: Invoice] }>()

const time = ref<TimeEntry[]>([])
const costs = ref<Disbursement[]>([])
const chosenTime = ref<TimeEntry[]>([])
const chosenCosts = ref<Disbursement[]>([])
const loading = ref(false)
const busy = ref(false)
const failure = ref<string | null>(null)

const count = computed(() => chosenTime.value.length + chosenCosts.value.length)
const available = computed(() => time.value.length + costs.value.length)

async function load() {
  loading.value = true
  try {
    const found = await unbilledWork(props.matterId)
    time.value = found.time
    costs.value = found.disbursements
    chosenTime.value = [...found.time]
    chosenCosts.value = [...found.disbursements]
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

watch(
  visible,
  (shown) => {
    if (!shown) return
    failure.value = null
    load()
  },
  { immediate: true },
)

async function save() {
  busy.value = true
  failure.value = null
  const chosen = chosenCharges(
    chosenTime.value.map((t) => t.id),
    chosenCosts.value.map((c) => c.id),
  )
  try {
    const invoice = props.invoiceId
      ? await chargeInvoice(props.invoiceId, chosen)
      : await createInvoice({ matterId: props.matterId, ...chosen })
    visible.value = false
    emit('done', invoice)
  } catch (e) {
    failure.value = messageOf(e)
    // Someone may have billed or written off part of it meanwhile.
    await load()
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <Dialog
    v-model:visible="visible"
    modal
    :header="invoiceId ? 'Add unbilled work' : 'Choose what to bill'"
    class="form-dialog"
    :style="{ width: 'min(56rem, 95vw)' }"
  >
    <Message v-if="failure" severity="error">{{ failure }}</Message>

    <p v-if="!loading && !available" class="hint">
      Nothing on this matter is waiting to be billed.
      <template v-if="!invoiceId">You can still start an empty draft, for a fixed fee.</template>
    </p>

    <template v-if="loading || time.length">
      <h4>Time</h4>
      <DataTable
        v-model:selection="chosenTime"
        :value="time"
        :loading="loading"
        data-key="id"
        size="small"
        scrollable
        scroll-height="18rem"
      >
        <Column selection-mode="multiple" header-style="width: 3rem" />
        <Column field="workDate" header="Date" />
        <Column field="staffName" header="By" />
        <Column field="description" header="Work" />
        <Column header="Time">
          <template #body="{ data }">{{ formatMinutes(data.chargeableMinutes) }}</template>
        </Column>
        <Column header="Before GST">
          <template #body="{ data }">{{ formatMoney(data.billableAmount) }}</template>
        </Column>
      </DataTable>
    </template>

    <template v-if="costs.length">
      <h4>Disbursements</h4>
      <DataTable
        v-model:selection="chosenCosts"
        :value="costs"
        data-key="id"
        size="small"
        scrollable
        scroll-height="14rem"
      >
        <Column selection-mode="multiple" header-style="width: 3rem" />
        <Column field="incurredOn" header="Date" />
        <Column field="description" header="Description" />
        <Column header="Before GST">
          <template #body="{ data }">{{ formatMoney(data.amountExGst) }}</template>
        </Column>
      </DataTable>
    </template>

    <template #footer>
      <span v-if="available" class="hint chosen">{{ count }} of {{ available }} chosen</span>
      <Button label="Cancel" text severity="secondary" @click="visible = false" />
      <Button
        :label="invoiceId ? 'Add to invoice' : count ? 'Draft invoice' : 'Start an empty draft'"
        :disabled="loading || (!!invoiceId && !count)"
        :loading="busy"
        @click="save"
      />
    </template>
  </Dialog>
</template>

<style scoped>
h4 {
  margin: 1rem 0 0.5rem;
}
.hint {
  color: var(--p-text-muted-color);
}
.chosen {
  margin-right: auto;
}
</style>
