<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import Dialog from 'primevue/dialog'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import { useToast } from 'primevue/usetoast'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import {
  ACCEPTED_FILES,
  DOCUMENT_KINDS,
  DOCUMENT_STATUSES,
  approveVersion,
  canApprove,
  getDocument,
  isWaitingScan,
  labelOf,
  regenerate,
  rescanFile,
  restoreVersion,
  saveFile,
  scanBadge,
  shortHash,
  sizeOf,
  updateDocument,
  uploadVersion,
  type DocumentKind,
  type DocumentStatus,
  type DocumentVersion,
  type LegalDocument,
  type VersionFile,
} from '../api'

/**
 * One document: its details, and every version, newest first, with its
 * files, who made it and whether it is approved. A version is never changed;
 * new uploads, restores and regenerations add versions.
 */
const props = defineProps<{ id: string }>()

const auth = useAuthStore()
const toast = useToast()

const found = ref<LegalDocument | null>(null)
const loading = ref(false)
const failure = ref<string | null>(null)
const busy = ref(false)

const canManage = computed(() => auth.can('documents.manage'))
const writable = computed(() => canManage.value && found.value?.status !== 'archived')
const versions = computed<DocumentVersion[]>(() => found.value?.versions ?? [])
const latestNumber = computed(() => versions.value[0]?.versionNumber ?? 0)

async function load() {
  loading.value = true
  failure.value = null
  try {
    found.value = await getDocument(Number(props.id))
    fillForm()
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

watch(() => props.id, load, { immediate: true })

function show(after: LegalDocument, message: string) {
  found.value = after
  fillForm()
  toast.add({ severity: 'success', summary: message, life: 3000 })
}

function report(e: unknown) {
  if (isStale(e)) {
    failure.value = 'Someone else changed this document. It has been reloaded.'
    load()
    return
  }
  toast.add({ severity: 'error', summary: messageOf(e), life: 6000 })
}

// ---- details -------------------------------------------------------------------------

const kindOptions = DOCUMENT_KINDS.map((k) => ({ label: labelOf(k), value: k }))
const statusOptions = DOCUMENT_STATUSES.map((s) => ({ label: labelOf(s), value: s }))
const form = reactive({
  title: '',
  kind: 'draft' as DocumentKind,
  category: '',
  status: 'active' as DocumentStatus,
  description: '',
})
const errors = ref<Record<string, string>>({})

function fillForm() {
  if (!found.value) return
  Object.assign(form, {
    title: found.value.title,
    kind: found.value.kind,
    category: found.value.category,
    status: found.value.status,
    description: found.value.description,
  })
}

async function saveDetails() {
  if (!found.value) return
  busy.value = true
  errors.value = {}
  try {
    show(await updateDocument(found.value.id, { ...form, version: found.value.version }), 'Saved')
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (!Object.keys(errors.value).length) report(e)
  } finally {
    busy.value = false
  }
}

// ---- files and versions --------------------------------------------------------------

async function download(file: VersionFile) {
  try {
    await saveFile(file.id)
  } catch (e) {
    report(e)
  }
}

async function scanAgain(file: VersionFile) {
  busy.value = true
  try {
    const after = await rescanFile(file.id)
    toast.add({
      severity: after.scanStatus === 'clean' ? 'success' : 'warn',
      summary: after.scanStatus === 'clean' ? 'Scanned clean' : scanBadge(after.scanStatus).label,
      life: 4000,
    })
    await load()
  } catch (e) {
    report(e)
  } finally {
    busy.value = false
  }
}

const chosen = ref<File | null>(null)
const versionNote = ref('')
const uploadError = ref('')

function pick(event: Event) {
  chosen.value = (event.target as HTMLInputElement).files?.[0] ?? null
}

async function addVersion() {
  if (!found.value) return
  uploadError.value = ''
  if (!chosen.value) {
    uploadError.value = 'Choose a file to upload.'
    return
  }
  busy.value = true
  try {
    show(await uploadVersion(found.value.id, chosen.value, versionNote.value), 'New version added')
    chosen.value = null
    versionNote.value = ''
  } catch (e) {
    uploadError.value = fieldErrorsOf(e).file ?? messageOf(e)
  } finally {
    busy.value = false
  }
}

async function restore(version: DocumentVersion) {
  if (!found.value) return
  busy.value = true
  try {
    show(
      await restoreVersion(found.value.id, version.id),
      `Version ${version.versionNumber} restored as a new version`,
    )
  } catch (e) {
    report(e)
  } finally {
    busy.value = false
  }
}

async function again(version: DocumentVersion) {
  if (version.generationRunId === '') return
  busy.value = true
  try {
    const made = await regenerate(version.generationRunId)
    show(
      made.document,
      made.reproduced
        ? 'Generated again: the Word document is identical'
        : 'Generated again, but the Word document differs from the first run',
    )
  } catch (e) {
    report(e)
  } finally {
    busy.value = false
  }
}

// ---- approval ------------------------------------------------------------------------

const approving = ref<DocumentVersion | null>(null)
const approvalNote = ref('')
const mayApprove = (v: DocumentVersion) => canApprove(v, auth.user?.id ?? 0, auth.can)

async function approve() {
  if (!found.value || !approving.value) return
  busy.value = true
  try {
    const target = approving.value
    show(
      await approveVersion(found.value.id, target.id, target.sha256, approvalNote.value),
      `Version ${target.versionNumber} approved`,
    )
    approving.value = null
    approvalNote.value = ''
  } catch (e) {
    report(e)
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <div class="page">
    <Message v-if="failure" severity="error">{{ failure }}</Message>
    <p v-else-if="loading && !found" class="hint">Loading…</p>

    <template v-if="found">
      <div class="head">
        <div>
          <h1>{{ found.title }}</h1>
          <p class="hint">
            <RouterLink :to="{ name: 'matter', params: { id: found.matterId } }"
              >Back to the matter</RouterLink
            >
            · {{ labelOf(found.kind) }}
            <template v-if="found.category"> · {{ found.category }}</template>
          </p>
        </div>
        <div class="tags">
          <Tag
            v-if="'versionNumber' in found.approvedVersion"
            :value="`Version ${found.approvedVersion.versionNumber} approved`"
            severity="success"
          />
          <Tag v-else value="No approved version" severity="secondary" />
          <Tag
            v-if="found.status !== 'active'"
            :value="labelOf(found.status)"
            severity="secondary"
          />
        </div>
      </div>

      <Card class="block">
        <template #title>Versions</template>
        <template #content>
          <DataTable :value="versions" data-key="id" size="small">
            <Column header="Version">
              <template #body="{ data }">
                <strong>{{ data.versionNumber }}</strong>
                <span v-if="data.versionNumber === latestNumber" class="hint small"> latest</span>
              </template>
            </Column>
            <Column header="Made">
              <template #body="{ data }">
                {{ labelOf(data.source) }}
                <template v-if="data.source === 'restored'">
                  from v{{
                    versions.find((v) => v.id === data.restoredFromVersionId)?.versionNumber
                  }}
                </template>
                <div class="hint small">
                  {{ data.createdByName }} · {{ data.createdAt.slice(0, 16).replace('T', ' ') }}
                </div>
                <div v-if="data.note" class="small">{{ data.note }}</div>
              </template>
            </Column>
            <Column header="Files">
              <template #body="{ data }">
                <div v-for="file in data.files" :key="file.id" class="file">
                  <Button
                    :label="file.originalName"
                    :icon="file.role === 'pdf' ? 'pi pi-file-pdf' : 'pi pi-download'"
                    text
                    size="small"
                    :disabled="file.scanStatus === 'infected'"
                    @click="download(file)"
                  />
                  <span class="hint small">{{ sizeOf(file.sizeBytes) }}</span>
                  <Tag
                    v-if="file.scanStatus !== 'clean'"
                    :value="scanBadge(file.scanStatus).label"
                    :severity="scanBadge(file.scanStatus).severity"
                  />
                  <Button
                    v-if="canManage && isWaitingScan(file.scanStatus)"
                    label="Scan again"
                    icon="pi pi-refresh"
                    text
                    size="small"
                    :loading="busy"
                    :aria-label="`Scan ${file.originalName} again`"
                    @click="scanAgain(file)"
                  />
                </div>
              </template>
            </Column>
            <Column header="Approval">
              <template #body="{ data }">
                <template v-if="data.approvedAt">
                  <Tag value="Approved" severity="success" />
                  <div class="hint small">
                    {{ data.approvedByName }} · {{ data.approvedAt.slice(0, 10) }}
                  </div>
                  <div class="hint small mono">{{ shortHash(data.approvedSha256) }}</div>
                </template>
                <span v-else class="hint small mono">{{ shortHash(data.sha256) }}</span>
              </template>
            </Column>
            <Column>
              <template #body="{ data }">
                <div class="actions">
                  <Button
                    v-if="mayApprove(data)"
                    label="Approve"
                    size="small"
                    @click="approving = data"
                  />
                  <Button
                    v-if="writable && data.versionNumber !== latestNumber"
                    label="Restore"
                    size="small"
                    text
                    :loading="busy"
                    @click="restore(data)"
                  />
                  <Button
                    v-if="writable && data.generationRunId !== ''"
                    label="Generate again"
                    size="small"
                    text
                    :loading="busy"
                    @click="again(data)"
                  />
                </div>
              </template>
            </Column>
          </DataTable>

          <form v-if="writable" class="upload" @submit.prevent="addVersion">
            <input type="file" :accept="ACCEPTED_FILES" @change="pick" />
            <InputText v-model="versionNote" placeholder="What changed (optional)" />
            <Button
              type="submit"
              label="Upload new version"
              icon="pi pi-upload"
              size="small"
              :loading="busy"
            />
            <small v-if="uploadError" class="error">{{ uploadError }}</small>
          </form>
        </template>
      </Card>

      <Card class="block">
        <template #title>Details</template>
        <template #content>
          <form class="grid" @submit.prevent="saveDetails">
            <label class="wide">
              Title
              <InputText v-model="form.title" :disabled="!canManage" :invalid="!!errors.title" />
              <small v-if="errors.title" class="error">{{ errors.title }}</small>
            </label>
            <label>
              Kind
              <Select
                v-model="form.kind"
                :options="kindOptions"
                option-label="label"
                option-value="value"
                :disabled="!canManage"
              />
            </label>
            <label>
              Status
              <Select
                v-model="form.status"
                :options="statusOptions"
                option-label="label"
                option-value="value"
                :disabled="!canManage"
              />
            </label>
            <label class="wide">
              Category
              <InputText v-model="form.category" :disabled="!canManage" />
            </label>
            <label class="wide">
              Description
              <Textarea v-model="form.description" rows="3" auto-resize :disabled="!canManage" />
            </label>
            <div v-if="canManage" class="wide">
              <Button type="submit" label="Save" size="small" :loading="busy" />
            </div>
          </form>
        </template>
      </Card>
    </template>

    <Dialog
      :visible="!!approving"
      modal
      header="Approve this version"
      :style="{ width: '32rem' }"
      @update:visible="(open: boolean) => !open && (approving = null)"
    >
      <template v-if="approving">
        <p>
          You are approving <strong>version {{ approving.versionNumber }}</strong> exactly as it is
          now. A later version is not covered.
        </p>
        <p class="hint small mono">SHA-256 {{ approving.sha256 }}</p>
        <label class="stack">
          Note (optional)
          <Textarea v-model="approvalNote" rows="2" auto-resize />
        </label>
      </template>
      <template #footer>
        <Button label="Cancel" text severity="secondary" @click="approving = null" />
        <Button label="Approve" :loading="busy" @click="approve" />
      </template>
    </Dialog>
  </div>
</template>

<style scoped>
.head {
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
  gap: 1rem;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.hint {
  color: var(--p-text-muted-color);
  margin: 0.25rem 0 1rem;
}
.small {
  font-size: 0.875rem;
  margin: 0;
}
.mono {
  font-family: ui-monospace, monospace;
  word-break: break-all;
}
.tags {
  display: flex;
  gap: 0.35rem;
}
.block {
  margin-bottom: 1rem;
}
.file {
  display: flex;
  align-items: center;
  gap: 0.35rem;
}
.actions {
  display: flex;
  gap: 0.25rem;
  justify-content: flex-end;
}
.upload {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
  margin-top: 1rem;
}
.grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.75rem;
}
.grid label,
.stack {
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
