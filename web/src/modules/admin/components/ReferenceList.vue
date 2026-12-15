<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import Card from 'primevue/card'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import Dialog from 'primevue/dialog'
import InputText from 'primevue/inputtext'
import ToggleSwitch from 'primevue/toggleswitch'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useToast } from 'primevue/usetoast'
import { useConfirm } from 'primevue/useconfirm'
import {
  createReference,
  deleteReference,
  listReference,
  updateReference,
  type ReferenceInput,
  type ReferenceKind,
  type ReferenceRecord,
} from '../api'
import { fieldErrorsOf, isStale, messageOf } from '../errors'

/**
 * One of the firm's reference lists (offices, departments, job titles): a
 * table and a create/edit dialog. Offices also carry an address and contact
 * details; the others a description.
 */
const props = defineProps<{
  kind: ReferenceKind
  title: string
  /** "office", for buttons and messages. */
  singular: string
  withAddress?: boolean
  canManage: boolean
}>()

const toast = useToast()
const confirm = useConfirm()

const rows = ref<ReferenceRecord[]>([])
const loading = ref(false)
const failure = ref<string | null>(null)

async function load() {
  loading.value = true
  failure.value = null
  try {
    rows.value = await listReference(props.kind)
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

onMounted(load)

// ---- dialog -----------------------------------------------------------------

const textFields = computed(() =>
  props.withAddress
    ? [
        { key: 'name', label: 'Name' },
        { key: 'code', label: 'Short code' },
        { key: 'street', label: 'Street' },
        { key: 'suburb', label: 'Suburb' },
        { key: 'state', label: 'State' },
        { key: 'postcode', label: 'Postcode' },
        { key: 'phone', label: 'Phone' },
        { key: 'email', label: 'Email' },
      ]
    : [
        { key: 'name', label: 'Name' },
        { key: 'description', label: 'Description' },
      ],
)

type TextKey =
  'name' | 'code' | 'street' | 'suburb' | 'state' | 'postcode' | 'phone' | 'email' | 'description'

const dialogOpen = ref(false)
const editing = ref<ReferenceRecord | null>(null)
const saving = ref(false)
const formError = ref<string | null>(null)
const fieldErrors = ref<Record<string, string>>({})
const showFormError = computed(() => !!formError.value && !Object.keys(fieldErrors.value).length)
const form = reactive<Record<TextKey, string> & { isActive: boolean }>({
  name: '',
  code: '',
  street: '',
  suburb: '',
  state: '',
  postcode: '',
  phone: '',
  email: '',
  description: '',
  isActive: true,
})

function open(record: ReferenceRecord | null) {
  editing.value = record
  for (const field of textFields.value) {
    form[field.key as TextKey] = record ? String(record[field.key as TextKey] ?? '') : ''
  }
  form.isActive = record ? record.isActive : true
  formError.value = null
  fieldErrors.value = {}
  dialogOpen.value = true
}

async function save() {
  saving.value = true
  formError.value = null
  fieldErrors.value = {}
  // Only this list's fields: an office's address is not sent for a department.
  const input: ReferenceInput = { isActive: form.isActive }
  for (const field of textFields.value) {
    input[field.key as TextKey] = form[field.key as TextKey]
  }
  try {
    if (editing.value) {
      await updateReference(props.kind, editing.value.id, {
        ...input,
        version: editing.value.version,
      })
    } else {
      await createReference(props.kind, input)
    }
    toast.add({
      severity: 'success',
      summary: `${capitalise(props.singular)} saved`,
      detail: form.name,
      life: 3000,
    })
    dialogOpen.value = false
    await load()
  } catch (e) {
    if (isStale(e)) {
      dialogOpen.value = false
      toast.add({ severity: 'warn', summary: 'Not saved', detail: messageOf(e), life: 6000 })
      await load()
      return
    }
    formError.value = messageOf(e)
    fieldErrors.value = fieldErrorsOf(e)
  } finally {
    saving.value = false
  }
}

function askDelete(record: ReferenceRecord) {
  confirm.require({
    header: `Delete ${props.singular}`,
    message: `Delete “${record.name}”?`,
    icon: 'pi pi-exclamation-triangle',
    rejectProps: { label: 'Cancel', severity: 'secondary', text: true },
    acceptProps: { label: 'Delete', severity: 'danger' },
    accept: async () => {
      try {
        await deleteReference(props.kind, record.id)
        toast.add({ severity: 'success', summary: 'Deleted', detail: record.name, life: 3000 })
        await load()
      } catch (e) {
        // In use: the API says how many people, and suggests making it inactive.
        toast.add({ severity: 'error', summary: 'Not deleted', detail: messageOf(e), life: 6000 })
      }
    },
  })
}

function capitalise(text: string) {
  return text.charAt(0).toUpperCase() + text.slice(1)
}
</script>

<template>
  <Card>
    <template #title>
      <div class="head">
        <span>{{ title }}</span>
        <Button
          v-if="canManage"
          :label="`New ${singular}`"
          icon="pi pi-plus"
          size="small"
          @click="open(null)"
        />
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error">{{ failure }}</Message>
      <DataTable :value="rows" :loading="loading" data-key="id" size="small">
        <Column field="name" header="Name" />
        <Column v-if="withAddress" field="suburb" header="Suburb" />
        <Column v-else field="description" header="Description" />
        <Column header="Status">
          <template #body="{ data }">
            <Tag
              :value="(data as ReferenceRecord).isActive ? 'active' : 'inactive'"
              :severity="(data as ReferenceRecord).isActive ? 'success' : 'warn'"
            />
          </template>
        </Column>
        <Column v-if="canManage" header="" class="actions">
          <template #body="{ data }">
            <Button
              icon="pi pi-pencil"
              text
              rounded
              :aria-label="`Edit ${(data as ReferenceRecord).name}`"
              @click="open(data as ReferenceRecord)"
            />
            <Button
              icon="pi pi-trash"
              text
              rounded
              severity="danger"
              :aria-label="`Delete ${(data as ReferenceRecord).name}`"
              @click="askDelete(data as ReferenceRecord)"
            />
          </template>
        </Column>
        <template #empty>None yet.</template>
      </DataTable>
    </template>
  </Card>

  <Dialog
    v-model:visible="dialogOpen"
    modal
    :header="editing ? `Edit ${singular}` : `New ${singular}`"
    :style="{ width: '30rem' }"
  >
    <form class="form" @submit.prevent="save">
      <Message v-if="showFormError" severity="error">{{ formError }}</Message>

      <template v-for="field in textFields" :key="field.key">
        <label :for="`${kind}-${field.key}`">{{ field.label }}</label>
        <InputText
          :id="`${kind}-${field.key}`"
          v-model="form[field.key as TextKey]"
          :invalid="!!fieldErrors[field.key]"
          :required="field.key === 'name'"
        />
        <small v-if="fieldErrors[field.key]" class="field-error">{{
          fieldErrors[field.key]
        }}</small>
      </template>

      <label :for="`${kind}-active`">Active</label>
      <ToggleSwitch v-model="form.isActive" :input-id="`${kind}-active`" />
      <small class="hint"
        >Inactive ones stay on the people who have them but cannot be newly given.</small
      >

      <div class="buttons">
        <Button label="Cancel" severity="secondary" text @click="dialogOpen = false" />
        <Button type="submit" :label="editing ? 'Save' : 'Create'" :loading="saving" />
      </div>
    </form>
  </Dialog>
</template>

<style scoped>
.head {
  display: flex;
  justify-content: space-between;
  align-items: center;
}
.form {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
.form label {
  font-weight: 500;
  margin-top: 0.5rem;
}
.hint {
  color: var(--p-text-muted-color);
}
.field-error {
  color: var(--p-red-500);
}
.buttons {
  display: flex;
  justify-content: flex-end;
  gap: 0.5rem;
  margin-top: 1rem;
}
</style>
