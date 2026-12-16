<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import DataTable, { type DataTableRowClickEvent } from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import Card from 'primevue/card'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import {
  createClause,
  createTemplate,
  listClauses,
  listTemplates,
  type Clause,
  type DocumentTemplate,
} from '../api'

/**
 * The firm's document templates and clauses. A template's or clause's text
 * is drafted, then approved; only approved text generates documents.
 */
const auth = useAuthStore()
const router = useRouter()

const canManage = computed(() => auth.can('templates.manage'))

const templates = ref<DocumentTemplate[]>([])
const clauses = ref<Clause[]>([])
const loading = ref(false)
const failure = ref<string | null>(null)

async function load() {
  loading.value = true
  failure.value = null
  try {
    const [found, clauseList] = await Promise.all([listTemplates(), listClauses()])
    templates.value = found.templates
    clauses.value = clauseList
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

onMounted(load)

const adding = ref<'none' | 'template' | 'clause'>('none')
const form = reactive({ name: '', clauseKey: '', category: '', body: '' })
const errors = ref<Record<string, string>>({})
const saving = ref(false)

function start(kind: 'template' | 'clause') {
  Object.assign(form, { name: '', clauseKey: '', category: '', body: '' })
  errors.value = {}
  adding.value = kind
}

async function create() {
  saving.value = true
  errors.value = {}
  try {
    if (adding.value === 'template') {
      const made = await createTemplate({
        name: form.name,
        category: form.category,
        body: form.body,
      })
      router.push({ name: 'document-template', params: { id: made.id } })
    } else {
      const made = await createClause({
        clauseKey: form.clauseKey,
        name: form.name,
        category: form.category,
        body: form.body,
      })
      router.push({ name: 'clause', params: { id: made.id } })
    }
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (!Object.keys(errors.value).length) failure.value = messageOf(e)
  } finally {
    saving.value = false
  }
}

const openTemplate = (e: DataTableRowClickEvent) =>
  router.push({ name: 'document-template', params: { id: (e.data as DocumentTemplate).id } })
const openClause = (e: DataTableRowClickEvent) =>
  router.push({ name: 'clause', params: { id: (e.data as Clause).id } })
</script>

<template>
  <div class="page">
    <div class="head">
      <h1>Document templates</h1>
      <div v-if="canManage" class="row">
        <Button label="New template" icon="pi pi-plus" @click="start('template')" />
        <Button label="New clause" icon="pi pi-plus" outlined @click="start('clause')" />
      </div>
    </div>

    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

    <Card v-if="adding !== 'none'" class="block">
      <template #title>{{ adding === 'template' ? 'New template' : 'New clause' }}</template>
      <template #content>
        <form class="grid" @submit.prevent="create">
          <label>
            Name
            <InputText v-model="form.name" :invalid="!!errors.name" />
            <small v-if="errors.name" class="error">{{ errors.name }}</small>
          </label>
          <label v-if="adding === 'clause'">
            Key (used in templates as clause:key)
            <InputText
              v-model="form.clauseKey"
              placeholder="revocation"
              :invalid="!!errors.clauseKey"
            />
            <small v-if="errors.clauseKey" class="error">{{ errors.clauseKey }}</small>
          </label>
          <label>
            Category
            <InputText v-model="form.category" placeholder="Wills" />
          </label>
          <label class="wide">
            Text
            <Textarea
              v-model="form.body"
              rows="8"
              auto-resize
              class="mono"
              :invalid="!!errors.body"
            />
            <small v-if="errors.body" class="error">{{ errors.body }}</small>
            <small class="hint"
              >Saved as a draft. Approve it on the next page before it can be used.</small
            >
          </label>
          <div class="wide row">
            <Button type="submit" label="Create" :loading="saving" />
            <Button label="Cancel" text severity="secondary" @click="adding = 'none'" />
          </div>
        </form>
      </template>
    </Card>

    <Card class="block">
      <template #title>Templates</template>
      <template #content>
        <DataTable
          :value="templates"
          :loading="loading"
          data-key="id"
          size="small"
          row-hover
          class="clickable"
          @row-click="openTemplate"
        >
          <template #empty>No templates yet.</template>
          <Column field="name" header="Name" />
          <Column field="category" header="Category" />
          <Column header="Approved">
            <template #body="{ data }">
              <Tag
                v-if="data.approvedVersionNumber !== ''"
                :value="`Version ${data.approvedVersionNumber}`"
                severity="success"
              />
              <span v-else class="hint">Not yet</span>
              <Tag v-if="data.hasDraft" value="Draft" severity="info" class="gap" />
            </template>
          </Column>
          <Column header="In use">
            <template #body="{ data }">{{ data.isActive ? 'Yes' : 'No' }}</template>
          </Column>
        </DataTable>
      </template>
    </Card>

    <Card class="block">
      <template #title>Clauses</template>
      <template #content>
        <DataTable
          :value="clauses"
          :loading="loading"
          data-key="id"
          size="small"
          row-hover
          class="clickable"
          @row-click="openClause"
        >
          <template #empty>No clauses yet.</template>
          <Column field="name" header="Name" />
          <Column header="Key">
            <template #body="{ data }"
              ><code>clause:{{ data.clauseKey }}</code></template
            >
          </Column>
          <Column field="category" header="Category" />
          <Column header="Approved">
            <template #body="{ data }">
              <Tag
                v-if="data.approvedVersionNumber !== ''"
                :value="`Version ${data.approvedVersionNumber}`"
                severity="success"
              />
              <span v-else class="hint">Not yet</span>
              <Tag v-if="data.hasDraft" value="Draft" severity="info" class="gap" />
            </template>
          </Column>
        </DataTable>
      </template>
    </Card>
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
.row {
  display: flex;
  gap: 0.5rem;
}
.block {
  margin-bottom: 1rem;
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
.mono {
  font-family: ui-monospace, monospace;
}
.gap {
  margin-left: 0.35rem;
}
.clickable :deep(tr) {
  cursor: pointer;
}
</style>
