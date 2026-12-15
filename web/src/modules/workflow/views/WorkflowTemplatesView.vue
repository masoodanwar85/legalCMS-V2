<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import DataTable, { type DataTableRowClickEvent } from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import Card from 'primevue/card'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import { listClassification, type ClassificationRecord } from '@/modules/setup/api'
import { createTemplate, listTemplates, type WorkflowTemplate } from '../api'

/**
 * The firm's workflow templates. Each one is a list of steps that becomes
 * tasks when it is started on a matter.
 */
const auth = useAuthStore()
const router = useRouter()

const canManage = computed(() => auth.can('workflow.manage'))

const rows = ref<WorkflowTemplate[]>([])
const types = ref<ClassificationRecord[]>([])
const loading = ref(false)
const failure = ref<string | null>(null)

const typeOptions = computed(() => [
  { label: 'Any matter type', value: 0 },
  ...types.value.map((t) => ({ label: t.name, value: t.id })),
])

async function load() {
  loading.value = true
  failure.value = null
  try {
    const [templates, typeList] = await Promise.all([
      listTemplates(),
      auth.can('setup.view') ? listClassification('matter-types') : Promise.resolve([]),
    ])
    rows.value = templates
    types.value = typeList
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

const form = reactive({ name: '', description: '', matterTypeId: 0 })
const errors = ref<Record<string, string>>({})
const saving = ref(false)

async function create() {
  saving.value = true
  errors.value = {}
  failure.value = null
  try {
    const created = await createTemplate({
      name: form.name.trim(),
      description: form.description.trim(),
      ...(form.matterTypeId ? { matterTypeId: form.matterTypeId } : {}),
    })
    router.push({ name: 'setup-workflow', params: { id: created.id } })
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    failure.value = messageOf(e)
  } finally {
    saving.value = false
  }
}

function open(event: DataTableRowClickEvent) {
  router.push({ name: 'setup-workflow', params: { id: (event.data as WorkflowTemplate).id } })
}

onMounted(load)
</script>

<template>
  <div class="page">
    <h1>Workflows</h1>
    <p class="hint">
      A workflow is a set of steps for a type of matter. Starting it on a matter turns its steps
      into dated tasks.
    </p>

    <Message v-if="failure" severity="error">{{ failure }}</Message>

    <Card v-if="canManage" class="new">
      <template #title>New workflow</template>
      <template #content>
        <form class="row" @submit.prevent="create">
          <label>
            Name
            <InputText v-model="form.name" maxlength="150" :invalid="!!errors.name" />
            <small v-if="errors.name" class="error">{{ errors.name }}</small>
          </label>
          <label class="grow">
            Description
            <InputText v-model="form.description" maxlength="1000" />
          </label>
          <label v-if="types.length">
            For
            <Select
              v-model="form.matterTypeId"
              :options="typeOptions"
              option-label="label"
              option-value="value"
            />
          </label>
          <Button
            type="submit"
            label="Create"
            icon="pi pi-plus"
            :loading="saving"
            :disabled="!form.name.trim()"
          />
        </form>
      </template>
    </Card>

    <DataTable
      :value="rows"
      :loading="loading"
      data-key="id"
      row-hover
      class="clickable"
      @row-click="open"
    >
      <Column field="name" header="Name" />
      <Column header="Matter type">
        <template #body="{ data }">
          {{ (data as WorkflowTemplate).matterTypeName || 'Any' }}
        </template>
      </Column>
      <Column header="Published">
        <template #body="{ data }">
          <Tag
            v-if="(data as WorkflowTemplate).publishedVersionId"
            value="Published"
            severity="success"
          />
          <Tag v-else value="Not yet" severity="secondary" />
          <Tag v-if="(data as WorkflowTemplate).draftVersionId" value="Draft" severity="info" />
        </template>
      </Column>
      <Column header="Active">
        <template #body="{ data }">
          <Tag
            :value="(data as WorkflowTemplate).isActive ? 'Active' : 'Switched off'"
            :severity="(data as WorkflowTemplate).isActive ? 'success' : 'secondary'"
          />
        </template>
      </Column>
      <template #empty>No workflows yet.</template>
    </DataTable>
  </div>
</template>

<style scoped>
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.hint {
  color: var(--p-text-muted-color);
  margin: 0.25rem 0 1rem;
}
.new {
  margin-bottom: 1rem;
}
.row {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-end;
  gap: 0.75rem;
}
.row label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.row .grow {
  flex: 1;
  min-width: 16rem;
}
.error {
  color: var(--p-red-500);
}
.clickable :deep(tbody tr) {
  cursor: pointer;
}
:deep(td .p-tag) {
  margin-right: 0.25rem;
}
</style>
