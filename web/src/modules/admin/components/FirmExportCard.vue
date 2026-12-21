<script setup lang="ts">
import { onBeforeUnmount, onMounted, ref } from 'vue'
import Card from 'primevue/card'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useToast } from 'primevue/usetoast'
import { downloadFirmExport, listFirmExports, startFirmExport, type FirmExport } from '../api'
import { messageOf } from '../errors'

const toast = useToast()

const exports = ref<FirmExport[]>([])
const failure = ref<string | null>(null)
const starting = ref(false)
let poll: ReturnType<typeof setTimeout> | undefined

const unfinished = () => exports.value.some((e) => e.status === 'pending' || e.status === 'running')

async function load() {
  try {
    exports.value = await listFirmExports()
    failure.value = null
  } catch (e) {
    failure.value = messageOf(e)
  }
  // Built in the background: look again until it is done.
  if (unfinished()) poll = setTimeout(load, 3000)
}

onMounted(load)
onBeforeUnmount(() => clearTimeout(poll))

async function start() {
  starting.value = true
  try {
    await startFirmExport()
    clearTimeout(poll)
    await load()
  } catch (e) {
    toast.add({ severity: 'error', summary: 'Not started', detail: messageOf(e), life: 6000 })
  } finally {
    starting.value = false
  }
}

async function download(row: FirmExport) {
  try {
    await downloadFirmExport(row.id)
  } catch (e) {
    toast.add({ severity: 'error', summary: 'Not downloaded', detail: messageOf(e), life: 6000 })
  }
}

const SEVERITY: Record<FirmExport['status'], string> = {
  pending: 'info',
  running: 'info',
  ready: 'success',
  failed: 'danger',
  expired: 'secondary',
}

const when = (iso: string) => (iso ? new Date(iso).toLocaleString() : '')
const size = (bytes: number) => (bytes ? `${(bytes / 1048576).toFixed(1)} MB` : '')
</script>

<template>
  <Card>
    <template #title>Export the firm's data</template>
    <template #content>
      <p class="muted">
        A ZIP of everything the firm holds: every record as JSON, and every stored document that may be downloaded.
        Passwords and other sign-in secrets are left out. Only the person who asks can download
        it, and it is deleted after 24 hours.
      </p>
      <Message v-if="failure" severity="error">{{ failure }}</Message>
      <Button
        label="Make an export"
        icon="pi pi-download"
        :loading="starting"
        :disabled="unfinished()"
        data-test="start-export"
        @click="start"
      />
      <DataTable v-if="exports.length" :value="exports" data-key="id" class="list">
        <Column header="Asked for">
          <template #body="{ data }">{{ when((data as FirmExport).createdAt) }}</template>
        </Column>
        <Column header="Status">
          <template #body="{ data }">
            <Tag :value="(data as FirmExport).status" :severity="SEVERITY[(data as FirmExport).status]" />
          </template>
        </Column>
        <Column header="Size">
          <template #body="{ data }">{{ size((data as FirmExport).sizeBytes) }}</template>
        </Column>
        <Column header="Deleted">
          <template #body="{ data }">{{ when((data as FirmExport).expiresAt) }}</template>
        </Column>
        <Column header="">
          <template #body="{ data }">
            <Button
              v-if="(data as FirmExport).canDownload"
              label="Download"
              icon="pi pi-download"
              text
              @click="download(data as FirmExport)"
            />
            <span v-else-if="(data as FirmExport).error" class="muted">{{
              (data as FirmExport).error
            }}</span>
          </template>
        </Column>
      </DataTable>
    </template>
  </Card>
</template>

<style scoped>
.muted {
  color: var(--p-text-muted-color);
}
.list {
  margin-top: 1rem;
}
</style>
