<script setup lang="ts">
import { computed, reactive, ref } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Message from 'primevue/message'
import AutoComplete from 'primevue/autocomplete'
import { useAuthStore } from '@/stores/auth'
import { useChanges } from '../useChanges'
import { pickedId, useContactSearch, type ContactPick } from '../useContactSearch'
import {
  SERVICE_METHODS,
  createService,
  deleteService,
  labelOf,
  whenOf,
  type Proceeding,
  type ServiceMethod,
} from '../api'

/** What was given to another party: to whom, how, when and by whom. */
const props = defineProps<{ proceeding: Proceeding; reload: () => Promise<void> }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('proceedings.manage'))
const { clear, busy, failure, errors, run, confirmRemove } = useChanges(() => props.reload())
const { matches, find } = useContactSearch()

const methodOptions = SERVICE_METHODS.map((value) => ({ label: labelOf(value), value }))
const filingOptions = computed(() =>
  (props.proceeding.filings ?? []).map((f) => ({ label: f.documentTitle, value: f.id })),
)

const adding = ref(false)
const form = reactive({
  documentTitle: '',
  servedOn: '',
  servedTime: '',
  serviceMethod: 'email' as ServiceMethod,
  recipient: null as ContactPick,
  servedBy: '',
  filingId: null as number | null,
})

function start() {
  clear()
  Object.assign(form, {
    documentTitle: '',
    servedOn: '',
    servedTime: '',
    serviceMethod: 'email',
    recipient: null,
    servedBy: '',
    filingId: null,
  })
  adding.value = true
}
defineExpose({ start })

async function add() {
  const { recipient, filingId, ...service } = form
  const contactId = pickedId(recipient)
  const input = {
    ...service,
    proceedingId: props.proceeding.id,
    // Someone who is not a contact is recorded by the name typed.
    ...(contactId
      ? { servedOnId: contactId }
      : { servedOnName: typeof recipient === 'string' ? recipient : '' }),
    ...(filingId ? { filingId } : {}),
  }
  if (await run(() => createService(input))) adding.value = false
}
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Service</span>
        <div v-if="canManage && !adding" class="actions">
          <Button label="Record service" size="small" @click="start" />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>
      <form v-if="adding" class="grid" @submit.prevent="add">
        <label class="wide">
          Document
          <InputText v-model="form.documentTitle" :invalid="!!errors.documentTitle" />
          <small v-if="errors.documentTitle" class="error">{{ errors.documentTitle }}</small>
        </label>
        <label>
          Served on
          <AutoComplete
            v-model="form.recipient"
            :suggestions="matches"
            option-label="displayName"
            fluid
            placeholder="Find a contact, or type a name"
            :invalid="!!errors.servedOnName || !!errors.servedOnId"
            @complete="find"
          />
          <small v-if="errors.servedOnName || errors.servedOnId" class="error">{{
            errors.servedOnName || errors.servedOnId
          }}</small> </label
        ><label>
          Method
          <Select
            v-model="form.serviceMethod"
            :options="methodOptions"
            option-label="label"
            option-value="value"
          /> </label
        ><label>
          Date
          <InputText v-model="form.servedOn" type="date" :invalid="!!errors.servedOn" />
          <small v-if="errors.servedOn" class="error">{{ errors.servedOn }}</small> </label
        ><label>
          Time
          <InputText v-model="form.servedTime" type="time" :invalid="!!errors.servedTime" />
          <small v-if="errors.servedTime" class="error">{{ errors.servedTime }}</small> </label
        ><label>
          Served by
          <InputText v-model="form.servedBy" :invalid="!!errors.servedBy" />
          <small v-if="errors.servedBy" class="error">{{ errors.servedBy }}</small> </label
        ><label v-if="filingOptions.length">
          Filed document
          <Select
            v-model="form.filingId"
            :options="filingOptions"
            option-label="label"
            option-value="value"
            show-clear
            placeholder="None"
          />
        </label>
        <div class="wide row">
          <Button
            type="submit"
            label="Add"
            size="small"
            :loading="busy"
            :disabled="!form.documentTitle.trim() || !form.servedOn"
          />
          <Button label="Cancel" size="small" text severity="secondary" @click="adding = false" />
        </div>
      </form>
      <ul class="list">
        <li v-for="s in proceeding.services ?? []" :key="s.id">
          <span class="grow">
            {{ s.documentTitle }} on {{ s.servedOnName }}
            <span class="hint small">
              {{
                [
                  labelOf(s.serviceMethod),
                  whenOf(s.servedOn, s.servedTime, ''),
                  s.servedBy && `by ${s.servedBy}`,
                ]
                  .filter(Boolean)
                  .join(' · ')
              }}
            </span>
          </span>
          <Button
            v-if="canManage"
            icon="pi pi-times"
            text
            size="small"
            severity="secondary"
            aria-label="Remove service"
            @click="confirmRemove('this record of service', () => deleteService(s.id))"
          />
        </li>
        <li v-if="!(proceeding.services ?? []).length" class="hint">No service recorded.</li>
      </ul>
    </template>
  </Card>
</template>

<style scoped src="../proceeding.css"></style>
