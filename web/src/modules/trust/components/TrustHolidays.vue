<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import Button from 'primevue/button'
import Card from 'primevue/card'
import Column from 'primevue/column'
import DataTable from 'primevue/datatable'
import InputText from 'primevue/inputtext'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import { addHoliday, listHolidays, removeHoliday, type TrustHoliday } from '../api'

/** The days, besides weekends, that the trust deadlines do not count as working days. */
const auth = useAuthStore()
const canManage = computed(() => auth.can('trust.manage'))

const rows = ref<TrustHoliday[]>([])
const failure = ref<string | null>(null)
const busy = ref(false)
const errors = ref<Record<string, string>>({})
const form = reactive({ holidayOn: '', name: '' })

async function attempt(work: () => Promise<unknown>) {
  busy.value = true
  errors.value = {}
  failure.value = null
  try {
    await work()
    rows.value = await listHolidays()
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (!Object.keys(errors.value).length) failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

onMounted(() => attempt(async () => {}))

const add = () =>
  attempt(async () => {
    await addHoliday(form.holidayOn, form.name)
    Object.assign(form, { holidayOn: '', name: '' })
  })
</script>

<template>
  <Card class="block">
    <template #title>Public holidays</template>
    <template #content>
      <p class="hint">
        Trust deadlines count working days: Monday to Friday, less the days listed here. A holiday
        missing from this list makes a deadline fall early, and lets costs be withdrawn on a bill
        before the person's time to object has run out.
      </p>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <form v-if="canManage" class="row" @submit.prevent="add">
        <label>
          Day
          <InputText v-model="form.holidayOn" type="date" :invalid="!!errors.holidayOn" />
          <small v-if="errors.holidayOn" class="error">{{ errors.holidayOn }}</small>
        </label>
        <label>
          Name
          <InputText v-model="form.name" placeholder="Labour Day" :invalid="!!errors.name" />
          <small v-if="errors.name" class="error">{{ errors.name }}</small>
        </label>
        <Button type="submit" label="Add holiday" :loading="busy" />
      </form>

      <DataTable :value="rows" data-key="id" size="small">
        <template #empty>No holidays listed.</template>
        <Column field="holidayOn" header="Day" />
        <Column field="name" header="Name" />
        <Column v-if="canManage" header="">
          <template #body="{ data }">
            <Button
              label="Remove"
              text
              size="small"
              severity="danger"
              :disabled="busy"
              @click="attempt(() => removeHoliday(data.id))"
            />
          </template>
        </Column>
      </DataTable>
    </template>
  </Card>
</template>

<style scoped>
.block {
  margin-top: 1rem;
}
.hint {
  margin-top: 0;
  color: var(--p-text-muted-color);
}
.row {
  display: flex;
  gap: 0.75rem;
  align-items: flex-end;
  margin-bottom: 0.75rem;
}
.row label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.error {
  color: var(--p-red-500);
}
</style>
