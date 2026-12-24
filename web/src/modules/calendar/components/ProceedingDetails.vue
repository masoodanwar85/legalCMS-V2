<script setup lang="ts">
import { computed, reactive, ref } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { useChanges } from '../useChanges'
import { PROCEEDING_STATUSES, labelOf, updateProceeding, type Proceeding } from '../api'

/** What the case is: read as plain text, changed in a form that Edit opens. */
const props = defineProps<{ proceeding: Proceeding; reload: () => Promise<void> }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('proceedings.manage'))
const { clear, busy, failure, errors, run } = useChanges(() => props.reload())

const statusOptions = PROCEEDING_STATUSES.map((value) => ({ label: labelOf(value), value }))

const valuesOf = (p: Proceeding) => ({
  title: p.title,
  courtName: p.courtName,
  registry: p.registry,
  division: p.division,
  fileNumber: p.fileNumber,
  status: p.status,
  commencedOn: p.commencedOn,
  concludedOn: p.concludedOn,
  notes: p.notes,
  /** The version these were read from, so a later change is never overwritten. */
  version: p.version,
})
const editing = ref(false)
const form = reactive(valuesOf(props.proceeding))

function edit() {
  clear()
  Object.assign(form, valuesOf(props.proceeding))
  editing.value = true
}

async function save() {
  if (await run(() => updateProceeding(props.proceeding.id, { ...form }))) editing.value = false
}
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Details</span>
        <div v-if="canManage && !editing" class="actions">
          <Button label="Edit" size="small" severity="secondary" outlined @click="edit" />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>
      <form v-if="editing" class="grid" @submit.prevent="save">
        <label class="wide">
          Title
          <InputText v-model="form.title" :invalid="!!errors.title" />
          <small v-if="errors.title" class="error">{{ errors.title }}</small> </label
        ><label class="wide">
          Court
          <InputText v-model="form.courtName" :invalid="!!errors.courtName" />
          <small v-if="errors.courtName" class="error">{{ errors.courtName }}</small> </label
        ><label>
          Registry
          <InputText v-model="form.registry" :invalid="!!errors.registry" />
          <small v-if="errors.registry" class="error">{{ errors.registry }}</small> </label
        ><label>
          Division or list
          <InputText v-model="form.division" :invalid="!!errors.division" />
          <small v-if="errors.division" class="error">{{ errors.division }}</small> </label
        ><label>
          File number
          <InputText v-model="form.fileNumber" :invalid="!!errors.fileNumber" />
          <small v-if="errors.fileNumber" class="error">{{ errors.fileNumber }}</small> </label
        ><label>
          Status
          <Select
            v-model="form.status"
            :options="statusOptions"
            option-label="label"
            option-value="value"
          /> </label
        ><label>
          Commenced
          <InputText v-model="form.commencedOn" type="date" :invalid="!!errors.commencedOn" />
          <small v-if="errors.commencedOn" class="error">{{ errors.commencedOn }}</small> </label
        ><label>
          Concluded
          <InputText v-model="form.concludedOn" type="date" :invalid="!!errors.concludedOn" />
          <small v-if="errors.concludedOn" class="error">{{ errors.concludedOn }}</small>
        </label>
        <label class="wide">
          Notes
          <Textarea v-model="form.notes" rows="2" auto-resize />
        </label>
        <div class="wide row">
          <Button type="submit" label="Save" size="small" :loading="busy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="editing = false" />
        </div>
      </form>
      <dl v-else class="grid">
        <div class="wide">
          <dt>Court</dt>
          <dd>{{ proceeding.courtName }}</dd>
        </div>
        <div>
          <dt>Registry</dt>
          <dd>{{ proceeding.registry || '—' }}</dd>
        </div>
        <div>
          <dt>Division or list</dt>
          <dd>{{ proceeding.division || '—' }}</dd>
        </div>
        <div>
          <dt>File number</dt>
          <dd>{{ proceeding.fileNumber || '—' }}</dd>
        </div>
        <div>
          <dt>Status</dt>
          <dd>{{ labelOf(proceeding.status) }}</dd>
        </div>
        <div>
          <dt>Commenced</dt>
          <dd>{{ proceeding.commencedOn || '—' }}</dd>
        </div>
        <div v-if="proceeding.concludedOn">
          <dt>Concluded</dt>
          <dd>{{ proceeding.concludedOn }}</dd>
        </div>
        <div v-if="proceeding.notes" class="wide pre">
          <dt>Notes</dt>
          <dd>{{ proceeding.notes }}</dd>
        </div>
      </dl>
    </template>
  </Card>
</template>

<style scoped src="../proceeding.css"></style>

<style scoped>
dl {
  margin: 0;
}
dt {
  color: var(--p-text-muted-color);
  font-size: 0.875rem;
}
dd {
  margin: 0.125rem 0 0;
  font-weight: 500;
}
.pre dd {
  white-space: pre-wrap;
  font-weight: 400;
}
</style>
