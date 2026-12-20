<script setup lang="ts">
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Message from 'primevue/message'
import Select from 'primevue/select'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import {
  getTemplate,
  inputsUsed,
  labelOf,
  listTemplates,
  type DocumentTemplate,
  type Generated,
  type GenerateFormInput,
  type LegalDocument,
} from '../api'

/**
 * Choose an approved template, type what it asks for, and generate. Opens
 * the document it makes.
 */
const props = defineProps<{
  generate: (templateId: number, input: GenerateFormInput) => Promise<Generated>
  /** The record the parent fills templates from (`will`). Only templates that use it are offered. */
  source?: string
  /** The title a new document starts with. */
  title?: string
  /** Documents a new version can be added to, instead of making a new document. */
  documents?: LegalDocument[]
}>()
const emit = defineEmits<{ cancel: []; stale: [] }>()

const router = useRouter()

const templates = ref<DocumentTemplate[] | null>(null)
const templateId = ref<number | null>(null)
const documentId = ref(0)
const title = ref(props.title ?? '')
const inputNames = ref<string[]>([])
const inputs = reactive<Record<string, string>>({})
const errors = ref<Record<string, string>>({})
const failure = ref<string | null>(null)
const busy = ref(false)

const templateOptions = computed(() =>
  (templates.value ?? [])
    .filter((t) => t.approvedVersionNumber !== '')
    .filter((t) =>
      props.source ? t.sources?.includes(props.source) : !t.sources || !t.sources.length,
    )
    .map((t) => ({ label: t.name, value: t.id })),
)
const documentOptions = computed(() => [
  { label: 'A new document', value: 0 },
  ...(props.documents ?? [])
    .filter((d) => d.status !== 'archived')
    .map((d) => ({ label: `A new version of ${d.title}`, value: d.id })),
])

onMounted(async () => {
  try {
    templates.value = (await listTemplates(true)).templates
  } catch (e) {
    failure.value = messageOf(e)
  }
})

watch(templateId, async (id) => {
  inputNames.value = []
  if (!id) return
  try {
    const found = await getTemplate(id)
    const approved = found.versions?.find((v) => v.status === 'approved')
    if (id !== templateId.value) return
    inputNames.value = approved ? inputsUsed(approved.body) : []
    for (const name of inputNames.value) {
      if (!(name in inputs)) inputs[name] = ''
    }
  } catch (e) {
    failure.value = messageOf(e)
  }
})

async function submit() {
  if (busy.value) return
  if (!templateId.value) {
    errors.value = { templateId: 'Choose a template.' }
    return
  }
  busy.value = true
  errors.value = {}
  failure.value = null
  try {
    const picked: Record<string, string> = {}
    for (const name of inputNames.value) picked[name] = inputs[name] ?? ''
    const made = await props.generate(templateId.value, {
      documentId: documentId.value || undefined,
      title: documentId.value ? undefined : title.value || undefined,
      inputs: picked,
    })
    router.push({ name: 'document', params: { id: made.document.id } })
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (isStale(e)) emit('stale')
    else if (!Object.keys(errors.value).length) failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <form class="grid" @submit.prevent="submit">
    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>
    <label>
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
      <small v-if="templates && !templateOptions.length" class="hint">
        {{
          source
            ? `No approved template uses the ${source}'s answers yet. Write one in Setup, Document templates.`
            : 'No approved templates yet.'
        }}
      </small>
    </label>
    <label v-if="documents?.length">
      Make
      <Select
        v-model="documentId"
        :options="documentOptions"
        option-label="label"
        option-value="value"
        :invalid="!!errors.documentId"
      />
      <small v-if="errors.documentId" class="error">{{ errors.documentId }}</small>
    </label>
    <label v-if="!documentId">
      Title
      <InputText v-model="title" placeholder="The template's name" :invalid="!!errors.title" />
      <small v-if="errors.title" class="error">{{ errors.title }}</small>
    </label>
    <label v-for="name in inputNames" :key="name">
      {{ labelOf(name.replace(/([A-Z])/g, ' $1').toLowerCase()) }}
      <InputText v-model="inputs[name]" />
    </label>
    <small v-if="errors.inputs || errors.status" class="error">
      {{ errors.inputs || errors.status }}
    </small>
    <p class="hint">Makes a Word document and a PDF. Read it before it is used.</p>
    <div class="row">
      <Button type="submit" label="Generate" size="small" :loading="busy" />
      <Button label="Cancel" size="small" text severity="secondary" @click="emit('cancel')" />
    </div>
  </form>
</template>

<style scoped>
.grid {
  display: grid;
  gap: 0.75rem;
  margin-top: 0.5rem;
}
.grid label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.row {
  display: flex;
  gap: 0.5rem;
}
.hint {
  margin: 0;
  font-size: 0.875rem;
  color: var(--p-text-muted-color);
}
.error {
  color: var(--p-red-500);
}
</style>
