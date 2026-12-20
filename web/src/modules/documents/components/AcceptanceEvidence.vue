<script setup lang="ts">
import { ref } from 'vue'
import { RouterLink } from 'vue-router'
import Button from 'primevue/button'
import Select from 'primevue/select'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import {
  ACCEPTED_FILES,
  attachEvidence,
  detachEvidence,
  listDocuments,
  uploadDocument,
  type EngagementDocument,
  type LegalDocument,
} from '../api'

/**
 * The signed letter behind one client's acceptance: the exact version of a
 * document of this matter, chosen from those on file or uploaded here.
 */
const props = defineProps<{
  matterId: number
  acceptance: { id: number; clientName: string }
  links: EngagementDocument[]
}>()
const emit = defineEmits<{ changed: [] }>()

const auth = useAuthStore()
const choosing = ref(false)
const documents = ref<LegalDocument[]>([])
const documentId = ref<number | null>(null)
const file = ref<File | null>(null)
const failure = ref<string | null>(null)
const busy = ref(false)

async function choose() {
  choosing.value = true
  documentId.value = null
  file.value = null
  failure.value = null
  try {
    documents.value = await listDocuments(props.matterId)
  } catch (e) {
    failure.value = messageOf(e)
  }
}

async function run(step: () => Promise<unknown>) {
  busy.value = true
  failure.value = null
  try {
    await step()
    choosing.value = false
    emit('changed')
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

const attach = () =>
  run(async () => {
    if (file.value) {
      const made = await uploadDocument(
        {
          matterId: props.matterId,
          title: `Signed engagement letter, ${props.acceptance.clientName}`.slice(0, 255),
          kind: 'executed',
        },
        file.value,
      )
      // On file now: if attaching fails, a second try must not upload it again.
      documents.value = [...documents.value, made]
      documentId.value = made.id
      file.value = null
    }
    if (documentId.value) await attachEvidence(props.acceptance.id, documentId.value)
  })
const remove = (link: EngagementDocument) => run(() => detachEvidence(link.id))
const pick = (event: Event) => {
  file.value = (event.target as HTMLInputElement).files?.[0] ?? null
}
</script>

<template>
  <div>
    <span v-for="link in links" :key="link.id" class="link">
      <i class="pi pi-paperclip" aria-hidden="true" />
      <RouterLink :to="{ name: 'document', params: { id: link.documentId } }">
        {{ link.title }} (version {{ link.versionNumber }})
      </RouterLink>
      <Button
        v-if="auth.can('documents.manage')"
        icon="pi pi-times"
        text
        size="small"
        severity="secondary"
        :disabled="busy"
        :aria-label="`Take ${link.title} off this acceptance`"
        @click="remove(link)"
      />
    </span>
    <Button
      v-if="auth.can('documents.manage') && !choosing"
      label="Attach signed letter"
      icon="pi pi-paperclip"
      text
      size="small"
      :aria-label="`Attach the letter signed by ${acceptance.clientName}`"
      @click="choose"
    />
    <form v-if="choosing" class="form" @submit.prevent="attach">
      <label v-if="documents.length">
        A document of this matter (its latest version)
        <Select
          v-model="documentId"
          :options="documents"
          option-label="title"
          option-value="id"
          show-clear
          :disabled="!!file"
          placeholder="Choose a document"
        />
      </label>
      <label>
        {{ documents.length ? 'Or upload the signed copy' : 'Upload the signed copy' }}
        <input type="file" :accept="ACCEPTED_FILES" @change="pick" />
      </label>
      <div class="row">
        <Button
          type="submit"
          label="Attach"
          size="small"
          :disabled="!file && !documentId"
          :loading="busy"
        />
        <Button label="Cancel" size="small" text severity="secondary" @click="choosing = false" />
      </div>
    </form>
    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>
  </div>
</template>

<style scoped>
.link {
  display: inline-flex;
  align-items: center;
  gap: 0.25rem;
  margin-right: 0.75rem;
}
.form,
.form label {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  align-items: flex-start;
}
.row {
  display: flex;
  gap: 0.5rem;
}
</style>
