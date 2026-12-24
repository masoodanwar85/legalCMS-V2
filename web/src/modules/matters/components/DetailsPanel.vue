<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import Message from 'primevue/message'
import { useToast } from 'primevue/usetoast'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import { listClassification, type ClassificationRecord } from '@/modules/setup/api'
import {
  STATUSES,
  choicesOf,
  displayValue,
  labelOf,
  listSetup,
  stagesFor,
  updateMatter,
  type Matter,
  type MatterGroup,
  type MatterInput,
  type Stage,
} from '../api'

/** What the matter is: read as plain text, changed in a form that Edit opens. */
const props = defineProps<{ matter: Matter }>()
const emit = defineEmits<{ changed: [] }>()

const auth = useAuthStore()
const toast = useToast()
const canManage = computed(() => auth.can('matters.manage'))

const editing = ref(false)
const saving = ref(false)
const failure = ref<string | null>(null)
const errors = ref<Record<string, string>>({})

// Pick lists, loaded when the form first opens and only when the user may read them.
const stages = ref<Stage[]>([])
const groups = ref<MatterGroup[]>([])
const types = ref<ClassificationRecord[]>([])
let listsLoaded = false

// Closing and reopening are done from the Closing card.
const statusOptions = STATUSES.filter((s) => s !== 'closed').map((value) => ({
  label: labelOf(value),
  value,
}))

const form = reactive({
  title: '',
  description: '',
  status: 'open' as Matter['status'],
  stageId: '' as number | '',
  matterTypeId: '' as number | '',
  matterGroupId: '' as number | '',
  openedOn: '',
  customFields: {} as Record<string, string>,
  /** The version these values were read from, so a later change is never overwritten. */
  version: 0,
})
const stageOptions = computed(() => stagesFor(stages.value, form.matterTypeId))

watch(
  () => props.matter.id,
  () => {
    editing.value = false
    failure.value = null
  },
)

async function edit() {
  failure.value = null
  errors.value = {}
  try {
    if (!listsLoaded && auth.can('setup.view')) {
      ;[stages.value, groups.value, types.value] = await Promise.all([
        listSetup<Stage>('matter-stages'),
        listSetup<MatterGroup>('matter-groups'),
        listClassification('matter-types'),
      ])
      listsLoaded = true
    }
  } catch (e) {
    failure.value = messageOf(e)
    return
  }
  const found = props.matter
  Object.assign(form, {
    title: found.title,
    description: found.description,
    status: found.status,
    stageId: found.stageId,
    matterTypeId: found.matterTypeId,
    matterGroupId: found.matterGroupId,
    openedOn: found.openedOn,
    customFields: Object.fromEntries(found.customFields.map((f) => [f.fieldKey, f.value])),
    version: found.version,
  })
  editing.value = true
}

async function save() {
  saving.value = true
  failure.value = null
  errors.value = {}
  const input: MatterInput = {
    title: form.title,
    description: form.description,
    status: form.status,
    openedOn: form.openedOn,
    customFields: form.customFields,
    version: form.version,
  }
  // Only send pick lists the user could see, so nothing is cleared by accident.
  if (auth.can('setup.view')) {
    input.stageId = form.stageId || 0
    input.matterTypeId = form.matterTypeId || 0
    input.matterGroupId = form.matterGroupId || 0
  }
  try {
    await updateMatter(props.matter.id, input)
    editing.value = false
    toast.add({ severity: 'success', summary: 'Saved', life: 2500 })
    emit('changed')
  } catch (e) {
    if (isStale(e)) {
      editing.value = false
      failure.value = 'Someone else changed this matter. It has been reloaded.'
      emit('changed')
    } else {
      errors.value = fieldErrorsOf(e)
      failure.value = messageOf(e)
    }
  } finally {
    saving.value = false
  }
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
          <InputText v-model="form.title" maxlength="255" :invalid="!!errors.title" />
          <small v-if="errors.title" class="error">{{ errors.title }}</small>
        </label>
        <label class="wide">
          Description
          <Textarea v-model="form.description" rows="3" auto-resize />
        </label>
        <div v-if="matter.status === 'closed'" class="readout">
          Status
          <strong>Closed</strong>
        </div>
        <label v-else>
          Status
          <Select
            v-model="form.status"
            :options="statusOptions"
            option-label="label"
            option-value="value"
            :invalid="!!errors.status"
          />
          <small v-if="errors.status" class="error">{{ errors.status }}</small>
        </label>
        <label v-if="auth.can('setup.view')">
          Matter type
          <Select
            v-model="form.matterTypeId"
            :options="types"
            option-label="name"
            option-value="id"
            show-clear
            placeholder="None"
            :invalid="!!errors.matterTypeId"
          />
          <small v-if="errors.matterTypeId" class="error">{{ errors.matterTypeId }}</small>
        </label>
        <label v-if="auth.can('setup.view')">
          Stage
          <Select
            v-model="form.stageId"
            :options="stageOptions"
            option-label="name"
            option-value="id"
            show-clear
            placeholder="None"
            :invalid="!!errors.stageId"
          />
          <small v-if="errors.stageId" class="error">{{ errors.stageId }}</small>
        </label>
        <label v-if="auth.can('setup.view')">
          Group
          <Select
            v-model="form.matterGroupId"
            :options="groups"
            option-label="name"
            option-value="id"
            show-clear
            placeholder="None"
          />
        </label>
        <label>
          Opened on
          <InputText v-model="form.openedOn" type="date" />
        </label>

        <template v-for="f in matter.customFields" :key="f.fieldId">
          <label>
            {{ f.label }}<span v-if="f.isRequired"> *</span>
            <Select
              v-if="f.fieldType === 'choice'"
              v-model="form.customFields[f.fieldKey]"
              :options="choicesOf(f)"
              show-clear
            />
            <Select
              v-else-if="f.fieldType === 'yes_no'"
              v-model="form.customFields[f.fieldKey]"
              :options="[
                { label: 'Yes', value: 'yes' },
                { label: 'No', value: 'no' },
              ]"
              option-label="label"
              option-value="value"
              show-clear
            />
            <InputText
              v-else
              v-model="form.customFields[f.fieldKey]"
              :type="f.fieldType === 'date' ? 'date' : f.fieldType === 'number' ? 'number' : 'text'"
            />
          </label>
        </template>
        <small v-if="errors.customFields" class="error wide">{{ errors.customFields }}</small>

        <div class="wide row">
          <Button type="submit" label="Save" :loading="saving" />
          <Button label="Cancel" text severity="secondary" @click="editing = false" />
        </div>
      </form>
      <dl v-else>
        <div class="wide">
          <dt>Title</dt>
          <dd>{{ matter.title }}</dd>
        </div>
        <div v-if="matter.description" class="wide">
          <dt>Description</dt>
          <dd class="pre">{{ matter.description }}</dd>
        </div>
        <div>
          <dt>Status</dt>
          <dd>{{ labelOf(matter.status) }}</dd>
        </div>
        <div>
          <dt>Matter type</dt>
          <dd>{{ matter.typeName || '—' }}</dd>
        </div>
        <div>
          <dt>Stage</dt>
          <dd>{{ matter.stageName || '—' }}</dd>
        </div>
        <div>
          <dt>Group</dt>
          <dd>{{ matter.groupName || '—' }}</dd>
        </div>
        <div>
          <dt>Opened on</dt>
          <dd>{{ matter.openedOn || '—' }}</dd>
        </div>
        <div v-if="matter.closedOn">
          <dt>Closed on</dt>
          <dd>{{ matter.closedOn }}</dd>
        </div>
        <div v-for="f in matter.customFields" :key="f.fieldId">
          <dt>{{ f.label }}</dt>
          <dd>{{ displayValue(f) }}</dd>
        </div>
      </dl>
    </template>
  </Card>
</template>

<style scoped>
.grid,
dl {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(min(12rem, 100%), 1fr));
  gap: 1rem;
  margin: 0;
}
.grid label,
.readout {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
dt {
  color: var(--p-text-muted-color);
  font-size: 0.875rem;
}
dd {
  margin: 0.125rem 0 0;
  font-weight: 500;
}
.pre {
  white-space: pre-wrap;
  font-weight: 400;
}
.wide {
  grid-column: 1 / -1;
}
.row {
  display: flex;
  gap: 0.5rem;
}
.error {
  color: var(--p-red-500);
}
</style>
