<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import Card from 'primevue/card'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import { listStaff, type StaffMember } from '@/modules/admin/api'
import { createRate, formatMoney, listRates, type BillingRate } from '../api'

/**
 * Fee earners' hourly rates. A rate is never edited: a new one starts on a
 * later date, and time already recorded keeps the rate it was charged at.
 */
const auth = useAuthStore()
const canSet = computed(() => auth.can('billing.rates'))

const rates = ref<BillingRate[]>([])
const staff = ref<StaffMember[]>([])
const loading = ref(false)
const failure = ref<string | null>(null)
const adding = ref(false)
const saving = ref(false)
const errors = ref<Record<string, string>>({})

const today = () => new Date().toLocaleDateString('en-CA', { timeZone: 'Australia/Sydney' })
const form = reactive({
  staffId: null as number | null,
  effectiveFrom: today(),
  hourlyRate: '',
  note: '',
})

const staffOptions = computed(() =>
  staff.value.map((s) => ({ label: s.displayName || `${s.firstName} ${s.lastName}`, value: s.id })),
)

async function load() {
  loading.value = true
  failure.value = null
  try {
    rates.value = await listRates()
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

async function start() {
  adding.value = true
  errors.value = {}
  Object.assign(form, { staffId: null, effectiveFrom: today(), hourlyRate: '', note: '' })
  if (!staff.value.length) {
    try {
      staff.value = (await listStaff(1, 100)).items
    } catch (e) {
      failure.value = messageOf(e)
    }
  }
}

async function save() {
  saving.value = true
  errors.value = {}
  try {
    await createRate({
      staffId: form.staffId ?? 0,
      effectiveFrom: form.effectiveFrom,
      hourlyRate: form.hourlyRate,
      note: form.note || undefined,
    })
    adding.value = false
    await load()
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (!Object.keys(errors.value).length) failure.value = messageOf(e)
  } finally {
    saving.value = false
  }
}

onMounted(load)
</script>

<template>
  <div class="page">
    <div class="head">
      <h1>Billing rates</h1>
      <Button v-if="canSet" label="New rate" icon="pi pi-plus" @click="start" />
    </div>

    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

    <Card v-if="adding" class="block">
      <template #title>New rate</template>
      <template #content>
        <form class="grid" @submit.prevent="save">
          <label>
            Fee earner
            <Select
              v-model="form.staffId"
              :options="staffOptions"
              option-label="label"
              option-value="value"
              filter
              :invalid="!!errors.staffId"
            />
            <small v-if="errors.staffId" class="error">{{ errors.staffId }}</small>
          </label>
          <label>
            From
            <InputText v-model="form.effectiveFrom" type="date" :invalid="!!errors.effectiveFrom" />
            <small v-if="errors.effectiveFrom" class="error">{{ errors.effectiveFrom }}</small>
          </label>
          <label>
            Hourly rate before GST
            <InputText
              v-model="form.hourlyRate"
              inputmode="decimal"
              :invalid="!!errors.hourlyRate"
            />
            <small v-if="errors.hourlyRate" class="error">{{ errors.hourlyRate }}</small>
          </label>
          <label>
            Note
            <InputText v-model="form.note" />
          </label>
          <p class="wide hint">Time already recorded keeps the rate it was charged at.</p>
          <div class="wide row">
            <Button type="submit" label="Save" :loading="saving" />
            <Button label="Cancel" text severity="secondary" @click="adding = false" />
          </div>
        </form>
      </template>
    </Card>

    <DataTable :value="rates" :loading="loading" data-key="id" size="small">
      <template #empty>No rates yet.</template>
      <Column field="staffName" header="Fee earner" />
      <Column field="effectiveFrom" header="From" />
      <Column header="Hourly rate">
        <template #body="{ data }">{{ formatMoney(data.hourlyRate) }}</template>
      </Column>
      <Column field="note" header="Note" />
      <Column field="createdByName" header="Set by" />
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
.wide {
  grid-column: 1 / -1;
}
.hint {
  color: var(--p-text-muted-color);
}
.error {
  color: var(--p-red-500);
}
</style>
