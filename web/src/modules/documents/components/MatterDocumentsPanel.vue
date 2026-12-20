<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import type { Matter } from '@/modules/matters/api'
import {
  ACCEPTED_FILES,
  DOCUMENT_KINDS,
  generateDocument,
  inputsUsed,
  labelOf,
  listDocuments,
  listTemplates,
  getTemplate,
  uploadDocument,
  type DocumentKind,
  type DocumentTemplate,
  type LegalDocument,
} from '../api'

/**
 * The documents of a matter: each with its latest version and whether a
 * version is approved. Upload a new document, or generate one from an
 * approved template.
 */
const props = defineProps<{ matter: Matter }>()

const auth = useAuthStore()
const router = useRouter()

const canManage = computed(() => auth.can('documents.manage'))

const documents = ref<LegalDocument[]>([])
const failure = ref<string | null>(null)
const busy = ref(false)
const mode = ref<'none' | 'upload' | 'generate'>('none')

async function load() {
  failure.value = null
  try {
    documents.value = await listDocuments(props.matter.id)
  } catch (e) {
    failure.value = messageOf(e)
  }
}

// Read again after every change: a signed letter may have been uploaded from the Engagement card.
watch(() => props.matter, load, { immediate: true })

const open = (found: LegalDocument) => router.push({ name: 'document', params: { id: found.id } })

const latestOf = (d: LegalDocument): number | null =>
  d.latestVersion && 'versionNumber' in d.latestVersion ? d.latestVersion.versionNumber : null
const approvedOf = (d: LegalDocument): number | null =>
  d.approvedVersion && 'versionNumber' in d.approvedVersion ? d.approvedVersion.versionNumber : null

// ---- upload --------------------------------------------------------------------------

const kindOptions = DOCUMENT_KINDS.map((k) => ({ label: labelOf(k), value: k }))
const form = reactive({ title: '', kind: 'draft' as DocumentKind, category: '' })
const chosen = ref<File | null>(null)
const errors = ref<Record<string, string>>({})

function pick(event: Event) {
  const input = event.target as HTMLInputElement
  chosen.value = input.files?.[0] ?? null
  if (chosen.value && !form.title) {
    form.title = chosen.value.name.replace(/\.[^.]+$/, '')
  }
}

async function upload() {
  errors.value = {}
  if (!chosen.value) {
    errors.value = { file: 'Choose a file to upload.' }
    return
  }
  busy.value = true
  try {
    const created = await uploadDocument({ ...form, matterId: props.matter.id }, chosen.value)
    router.push({ name: 'document', params: { id: created.id } })
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (!Object.keys(errors.value).length) failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

// ---- generate ------------------------------------------------------------------------

const templates = ref<DocumentTemplate[]>([])
const templateId = ref<number | null>(null)
const inputNames = ref<string[]>([])
const inputs = reactive<Record<string, string>>({})
const generateTitle = ref('')

const templateOptions = computed(() =>
  templates.value
    .filter((t) => t.approvedVersionNumber !== '')
    .map((t) => ({ label: t.name, value: t.id })),
)

async function startGenerate() {
  mode.value = 'generate'
  errors.value = {}
  try {
    templates.value = (await listTemplates(true)).templates
  } catch (e) {
    failure.value = messageOf(e)
  }
}

watch(templateId, async (id) => {
  inputNames.value = []
  if (!id) return
  try {
    const found = await getTemplate(id)
    const approved = found.versions?.find((v) => v.status === 'approved')
    inputNames.value = approved ? inputsUsed(approved.body) : []
    for (const name of inputNames.value) {
      if (!(name in inputs)) inputs[name] = ''
    }
  } catch (e) {
    failure.value = messageOf(e)
  }
})

async function generate() {
  if (!templateId.value) {
    errors.value = { templateId: 'Choose a template.' }
    return
  }
  busy.value = true
  errors.value = {}
  try {
    const picked: Record<string, string> = {}
    for (const name of inputNames.value) picked[name] = inputs[name] ?? ''
    const made = await generateDocument(templateId.value, {
      matterId: props.matter.id,
      title: generateTitle.value || undefined,
      inputs: picked,
    })
    router.push({ name: 'document', params: { id: made.document.id } })
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (!Object.keys(errors.value).length) failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <Card>
    <template #title>Documents</template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <ul class="list">
        <li v-for="d in documents" :key="d.id" @click="open(d)">
          <i class="pi pi-file" aria-hidden="true" />
          <span class="title">
            {{ d.title }}
            <span class="hint small">
              {{ labelOf(d.kind) }}
              <template v-if="d.category"> · {{ d.category }}</template>
              <template v-if="latestOf(d)"> · version {{ latestOf(d) }}</template>
            </span>
          </span>
          <Tag v-if="approvedOf(d)" :value="`v${approvedOf(d)} approved`" severity="success" />
          <Tag v-if="d.status !== 'active'" :value="labelOf(d.status)" severity="secondary" />
        </li>
        <li v-if="!documents.length" class="hint">No documents.</li>
      </ul>

      <div v-if="canManage && mode === 'none'" class="row">
        <Button label="Upload" icon="pi pi-upload" text size="small" @click="mode = 'upload'" />
        <Button
          label="Generate from template"
          icon="pi pi-file-edit"
          text
          size="small"
          @click="startGenerate"
        />
      </div>

      <form v-if="mode === 'upload'" class="grid" @submit.prevent="upload">
        <label class="wide">
          File
          <input type="file" :accept="ACCEPTED_FILES" @change="pick" />
          <small v-if="errors.file" class="error">{{ errors.file }}</small>
        </label>
        <label class="wide">
          Title
          <InputText v-model="form.title" :invalid="!!errors.title" />
          <small v-if="errors.title" class="error">{{ errors.title }}</small>
        </label>
        <label>
          Kind
          <Select
            v-model="form.kind"
            :options="kindOptions"
            option-label="label"
            option-value="value"
          />
        </label>
        <label>
          Category
          <InputText v-model="form.category" placeholder="Correspondence" />
        </label>
        <div class="wide row">
          <Button type="submit" label="Upload" size="small" :loading="busy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="mode = 'none'" />
        </div>
      </form>

      <form v-if="mode === 'generate'" class="grid" @submit.prevent="generate">
        <label class="wide">
          Template
          <Select
            v-model="templateId"
            :options="templateOptions"
            option-label="label"
            option-value="value"
            placeholder="Choose an approved template"
            :invalid="!!errors.templateId"
          />
          <small v-if="errors.templateId" class="error">{{ errors.templateId }}</small>
          <small v-if="!templateOptions.length" class="hint">No approved templates yet.</small>
        </label>
        <label class="wide">
          Title
          <InputText v-model="generateTitle" placeholder="The template's name" />
        </label>
        <label v-for="name in inputNames" :key="name" class="wide">
          {{ labelOf(name.replace(/([A-Z])/g, ' $1').toLowerCase()) }}
          <InputText v-model="inputs[name]" />
        </label>
        <small v-if="errors.inputs" class="wide error">{{ errors.inputs }}</small>
        <p class="wide hint small">Makes a Word document and a PDF as a new document.</p>
        <div class="wide row">
          <Button type="submit" label="Generate" size="small" :loading="busy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="mode = 'none'" />
        </div>
      </form>
    </template>
  </Card>
</template>

<style scoped>
.hint {
  color: var(--p-text-muted-color);
}
.small {
  font-size: 0.875rem;
}
.list {
  list-style: none;
  padding: 0;
  margin: 0 0 0.5rem;
}
.list li {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.35rem 0;
  cursor: pointer;
  border-bottom: 1px solid var(--p-content-border-color);
}
.list li:hover {
  background: var(--p-content-hover-background);
}
.title {
  flex: 1;
  display: flex;
  flex-direction: column;
}
.row {
  display: flex;
  gap: 0.5rem;
}
.grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.75rem;
  margin-top: 0.5rem;
}
.grid label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.wide {
  grid-column: 1 / -1;
}
.error {
  color: var(--p-red-500);
}
</style>
