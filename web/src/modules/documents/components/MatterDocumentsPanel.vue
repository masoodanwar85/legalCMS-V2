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
  labelOf,
  listDocuments,
  uploadDocument,
  type DocumentKind,
  type GenerateFormInput,
  type LegalDocument,
} from '../api'
import GenerateForm from './GenerateForm.vue'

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

const generate = (templateId: number, input: GenerateFormInput) =>
  generateDocument(templateId, { ...input, matterId: props.matter.id })

defineExpose({ start: (what: 'upload' | 'generate') => (mode.value = what) })
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Documents</span>
        <div v-if="canManage && mode === 'none'" class="actions">
          <Button
            label="Generate from template"
            size="small"
            severity="secondary"
            outlined
            @click="mode = 'generate'"
          />
          <Button label="Upload" size="small" @click="mode = 'upload'" />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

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

      <GenerateForm v-if="mode === 'generate'" :generate="generate" @cancel="mode = 'none'" />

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
