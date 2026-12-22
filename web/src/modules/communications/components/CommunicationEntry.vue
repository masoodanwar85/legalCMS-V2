<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Message from 'primevue/message'
import Tag from 'primevue/tag'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import { ACCEPTED_FILES, scanBadge, sizeOf } from '@/modules/documents/api'
import {
  attachFile,
  getCommunication,
  personLabel,
  saveAsDocument,
  saveCommunicationFile,
  withdrawCommunication,
  type Communication,
  type CommunicationFile,
  type PersonRole,
} from '../api'

/** One entry opened: who, what was said in full, its files, and what may be done with it. */
const props = defineProps<{ id: number }>()
const emit = defineEmits<{ changed: []; correct: [entry: Communication] }>()

const auth = useAuthStore()
const canRecord = computed(() => auth.can('communications.manage'))
const canFile = computed(() => auth.can('documents.manage'))

const entry = ref<Communication | null>(null)
const failure = ref<string | null>(null)
const busy = ref(false)

const ROLE_LABELS: Record<PersonRole, string> = {
  from: 'From',
  to: 'To',
  cc: 'Copied to',
  bcc: 'Blind copied to',
  spoke_with: 'Spoke with',
  present: 'Present',
}
const people = computed(() =>
  (Object.keys(ROLE_LABELS) as PersonRole[])
    .map((role) => ({
      label: ROLE_LABELS[role],
      names: (entry.value?.participants ?? [])
        .filter((p) => p.role === role)
        .map(personLabel)
        .join(', '),
    }))
    .filter((r) => r.names),
)

async function load() {
  failure.value = null
  const asked = props.id
  try {
    const found = await getCommunication(asked)
    if (asked === props.id) entry.value = found
  } catch (e) {
    failure.value = messageOf(e)
  }
}
watch(() => props.id, load, { immediate: true })

/** Run one change, and show what the entry is afterwards. */
async function change(step: () => Promise<Communication | void>) {
  busy.value = true
  failure.value = null
  try {
    const after = await step()
    if (after) entry.value = after
    else await load()
    emit('changed')
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

const isOpen = computed(() => entry.value !== null && !entry.value.withdrawnAt)

// ---- files --------------------------------------------------------------------------

const picker = ref<HTMLInputElement | null>(null)
async function addFile(event: Event) {
  const input = event.target as HTMLInputElement
  const file = input.files?.[0]
  input.value = ''
  if (file) await change(() => attachFile(props.id, file))
}

async function download(file: CommunicationFile) {
  failure.value = null
  try {
    await saveCommunicationFile(file.id)
  } catch (e) {
    failure.value = messageOf(e)
  }
}

const toDocument = (file: CommunicationFile) =>
  change(async () => {
    await saveAsDocument(file.id)
  })

// ---- withdrawing --------------------------------------------------------------------

const withdrawing = ref(false)
const reason = ref('')
const reasonError = ref('')
async function withdraw() {
  reasonError.value = ''
  if (!reason.value.trim()) {
    reasonError.value = 'Say why, for whoever reads the record later.'
    return
  }
  busy.value = true
  failure.value = null
  try {
    entry.value = await withdrawCommunication(props.id, reason.value)
    withdrawing.value = false
    emit('changed')
  } catch (e) {
    reasonError.value = fieldErrorsOf(e).reason ?? ''
    failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <div class="entry">
    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

    <template v-if="entry">
      <p v-if="entry.withdrawnAt" class="hint">
        Withdrawn by {{ entry.withdrawnByName }}: “{{ entry.withdrawnReason }}”.
        <template v-if="entry.isHidden">
          What it said is kept, and can be read by someone who may withdraw entries.
        </template>
      </p>

      <template v-if="!entry.isHidden">
        <dl>
          <template v-for="r in people" :key="r.label">
            <dt>{{ r.label }}</dt>
            <dd>{{ r.names }}</dd>
          </template>
          <template v-if="entry.durationMinutes !== ''">
            <dt>Length</dt>
            <dd>{{ entry.durationMinutes }} minutes</dd>
          </template>
        </dl>

        <p class="body">{{ entry.body || 'No text.' }}</p>

        <ul v-if="entry.files.length" class="files" aria-label="Files">
          <li v-for="f in entry.files" :key="f.id">
            <i :class="f.role === 'original' ? 'pi pi-envelope' : 'pi pi-paperclip'" />
            <span class="name">
              {{ f.role === 'original' ? 'Original email' : f.originalName }}
              <span v-if="f.isKept" class="hint">{{ sizeOf(f.sizeBytes) }}</span>
              <span v-else class="hint">
                {{ f.notKeptReason }}. It is inside the original email.
              </span>
            </span>
            <Tag
              v-if="f.isKept && f.scanStatus && f.scanStatus !== 'clean'"
              :value="scanBadge(f.scanStatus).label"
              :severity="scanBadge(f.scanStatus).severity"
            />
            <Button
              v-if="f.isKept"
              label="Download"
              text
              size="small"
              :aria-label="`Download ${f.originalName}`"
              @click="download(f)"
            />
            <RouterLink
              v-if="f.documentId && auth.can('documents.view')"
              :to="{ name: 'document', params: { id: f.documentId } }"
            >
              Open document
            </RouterLink>
            <Button
              v-else-if="f.isKept && !f.documentId && f.role !== 'original' && canFile && isOpen"
              label="Save as document"
              text
              size="small"
              :disabled="busy"
              :aria-label="`Save ${f.originalName} as a document`"
              @click="toDocument(f)"
            />
          </li>
        </ul>
      </template>

      <p class="hint small">
        {{ entry.source === 'imported' ? 'Saved' : 'Recorded' }} by {{ entry.recordedByName }}
      </p>

      <div v-if="isOpen && canRecord && !withdrawing" class="row">
        <Button
          v-if="entry.source === 'typed' && !entry.correctedById"
          label="Correct"
          icon="pi pi-pencil"
          text
          size="small"
          @click="emit('correct', entry)"
        />
        <Button
          label="Add a file"
          icon="pi pi-paperclip"
          text
          size="small"
          :loading="busy"
          @click="picker?.click()"
        />
        <input
          ref="picker"
          type="file"
          hidden
          aria-label="File to add"
          :accept="ACCEPTED_FILES"
          @change="addFile"
        />
        <Button
          v-if="entry.canWithdraw"
          label="Withdraw"
          icon="pi pi-ban"
          text
          size="small"
          severity="danger"
          @click="withdrawing = true"
        />
      </div>

      <form v-if="withdrawing && isOpen" class="withdraw" @submit.prevent="withdraw">
        <p class="hint">
          Use this for an entry on the wrong matter. It is not deleted: that it was here, who
          withdrew it and why stay in view. This cannot be undone.
          <template v-if="entry.files.some((f) => f.documentId)">
            Files already saved as documents stay in Documents.
          </template>
        </p>
        <label>
          Why
          <InputText v-model="reason" maxlength="1000" :invalid="!!reasonError" />
          <small v-if="reasonError" class="error">{{ reasonError }}</small>
        </label>
        <div class="row">
          <Button
            type="submit"
            label="Withdraw entry"
            size="small"
            severity="danger"
            :loading="busy"
          />
          <Button
            label="Cancel"
            size="small"
            text
            severity="secondary"
            @click="withdrawing = false"
          />
        </div>
      </form>
    </template>
  </div>
</template>

<style scoped>
.entry {
  padding: 0.5rem 0 0.75rem 1.75rem;
}
.hint {
  color: var(--p-text-muted-color);
}
.small {
  font-size: 0.875rem;
}
dl {
  display: grid;
  grid-template-columns: max-content minmax(0, 1fr);
  gap: 0.15rem 0.75rem;
  margin: 0.5rem 0 0;
  font-size: 0.9rem;
}
dt {
  color: var(--p-text-muted-color);
}
dd {
  margin: 0;
  overflow-wrap: anywhere;
}
.body {
  white-space: pre-wrap;
  overflow-wrap: anywhere;
  max-height: 24rem;
  overflow-y: auto;
}
.files {
  list-style: none;
  padding: 0;
  margin: 0;
}
.files li {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
}
.name {
  overflow-wrap: anywhere;
}
.row {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
}
.withdraw,
.withdraw label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.error {
  color: var(--p-red-500);
}
</style>
