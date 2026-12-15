<script setup lang="ts">
import { computed, onMounted, reactive, ref, watch } from 'vue'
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
  PARENT_PARAM,
  createClassification,
  deleteClassification,
  listClassification,
  updateClassification,
  type ClassificationInput,
  type ClassificationKind,
  type ClassificationRecord,
} from '../api'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'

/**
 * One level of the firm's classification: practice areas, the matter types of
 * the chosen area, or the subtypes of the chosen type. A table, a selected row
 * that drives the next level, and a create/edit dialog.
 */
const props = defineProps<{
  kind: ClassificationKind
  title: string
  /** "practice area", for buttons and messages. */
  singular: string
  canManage: boolean
  /** The chosen parent, for types and subtypes. Nothing is listed without one. */
  parentId?: number | null
  /** Shown instead of the list while no parent is chosen. */
  needsParent?: string
}>()

const emit = defineEmits<{ select: [record: ClassificationRecord | null] }>()

const toast = useToast()
const confirm = useConfirm()

const parentParam = PARENT_PARAM[props.kind]
const waitingForParent = computed(() => !!parentParam && !props.parentId)

const rows = ref<ClassificationRecord[]>([])
const selected = ref<ClassificationRecord | null>(null)
const loading = ref(false)
const failure = ref<string | null>(null)

async function load() {
  failure.value = null
  if (waitingForParent.value) {
    rows.value = []
    return
  }
  loading.value = true
  try {
    rows.value = await listClassification(props.kind, props.parentId ?? undefined)
    // Keep the selection if it is still there, so the next level stays put.
    const still = rows.value.find((r) => r.id === selected.value?.id) ?? null
    choose(still)
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

function choose(record: ClassificationRecord | null) {
  selected.value = record
  emit('select', record)
}

onMounted(load)
watch(
  () => props.parentId,
  () => {
    choose(null)
    load()
  },
)

// ---- dialog -----------------------------------------------------------------

const fields = [
  { key: 'name', label: 'Name' },
  { key: 'code', label: 'Short code' },
  { key: 'description', label: 'Description' },
] as const

type TextKey = (typeof fields)[number]['key']

const dialogOpen = ref(false)
const editing = ref<ClassificationRecord | null>(null)
const saving = ref(false)
const formError = ref<string | null>(null)
const fieldErrors = ref<Record<string, string>>({})
const showFormError = computed(() => !!formError.value && !Object.keys(fieldErrors.value).length)
const form = reactive<Record<TextKey, string> & { isActive: boolean }>({
  name: '',
  code: '',
  description: '',
  isActive: true,
})

function open(record: ClassificationRecord | null) {
  editing.value = record
  for (const field of fields) {
    form[field.key] = record ? String(record[field.key] ?? '') : ''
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
  const input: ClassificationInput = {
    name: form.name,
    code: form.code,
    description: form.description,
    isActive: form.isActive,
  }
  if (parentParam && !editing.value && props.parentId) {
    input[parentParam] = props.parentId
  }
  try {
    if (editing.value) {
      await updateClassification(props.kind, editing.value.id, {
        ...input,
        version: editing.value.version,
      })
    } else {
      await createClassification(props.kind, input)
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

function askDelete(record: ClassificationRecord) {
  confirm.require({
    header: `Delete ${props.singular}`,
    message: `Delete “${record.name}”?`,
    icon: 'pi pi-exclamation-triangle',
    rejectProps: { label: 'Cancel', severity: 'secondary', text: true },
    acceptProps: { label: 'Delete', severity: 'danger' },
    accept: async () => {
      try {
        await deleteClassification(props.kind, record.id)
        toast.add({ severity: 'success', summary: 'Deleted', detail: record.name, life: 3000 })
        await load()
      } catch (e) {
        // In use: the API says what sits under it, and suggests making it inactive.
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
          :disabled="waitingForParent"
          @click="open(null)"
        />
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error">{{ failure }}</Message>
      <p v-if="waitingForParent" class="hint">{{ needsParent }}</p>
      <DataTable
        v-else
        :value="rows"
        :loading="loading"
        :selection="selected"
        selection-mode="single"
        data-key="id"
        size="small"
        @row-select="choose($event.data as ClassificationRecord)"
        @row-unselect="choose(null)"
      >
        <Column field="name" header="Name" />
        <Column field="code" header="Code" />
        <Column header="Status">
          <template #body="{ data }">
            <Tag
              :value="(data as ClassificationRecord).isActive ? 'active' : 'inactive'"
              :severity="(data as ClassificationRecord).isActive ? 'success' : 'warn'"
            />
          </template>
        </Column>
        <Column v-if="canManage" header="" class="actions">
          <template #body="{ data }">
            <Button
              icon="pi pi-pencil"
              text
              rounded
              :aria-label="`Edit ${(data as ClassificationRecord).name}`"
              @click.stop="open(data as ClassificationRecord)"
            />
            <Button
              icon="pi pi-trash"
              text
              rounded
              severity="danger"
              :aria-label="`Delete ${(data as ClassificationRecord).name}`"
              @click.stop="askDelete(data as ClassificationRecord)"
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

      <template v-for="field in fields" :key="field.key">
        <label :for="`${kind}-${field.key}`">{{ field.label }}</label>
        <InputText
          :id="`${kind}-${field.key}`"
          v-model="form[field.key]"
          :invalid="!!fieldErrors[field.key]"
          :required="field.key === 'name'"
        />
        <small v-if="fieldErrors[field.key]" class="field-error">{{
          fieldErrors[field.key]
        }}</small>
      </template>

      <label :for="`${kind}-active`">Active</label>
      <ToggleSwitch v-model="form.isActive" :input-id="`${kind}-active`" />
      <small class="hint">Inactive ones stay on existing records but cannot be newly chosen.</small>

      <small v-if="parentParam && fieldErrors[parentParam]" class="field-error">{{
        fieldErrors[parentParam]
      }}</small>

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
