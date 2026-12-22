<script setup lang="ts">
/** Bring a firm's existing contacts, clients and open matters in from a spreadsheet. */
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import Button from 'primevue/button'
import Card from 'primevue/card'
import Checkbox from 'primevue/checkbox'
import Column from 'primevue/column'
import DataTable from 'primevue/datatable'
import Message from 'primevue/message'
import ProgressBar from 'primevue/progressbar'
import Tag from 'primevue/tag'
import { useConfirm } from 'primevue/useconfirm'
import { useToast } from 'primevue/usetoast'
import { messageOf } from '@/modules/admin/errors'
import RowTable from '../components/RowTable.vue'
import {
  addedLine,
  decideRows,
  decisionFrom,
  discardImport,
  downloadTemplate,
  getImport,
  listImports,
  runImport,
  undoImport,
  uploadImport,
  type DataImport,
  type Decisions,
  type Sheet,
} from '../api'

const POLL_MS = 3000

const toast = useToast()
const confirm = useConfirm()

const current = ref<DataImport | null>(null)
const past = ref<DataImport[]>([])
const failure = ref<string | null>(null)
const busy = ref<'' | 'upload' | 'save' | 'run' | 'undo' | 'discard' | 'template'>('')
const loading = ref(true)
const acting = ref(false)
const pending = ref<Record<Sheet, Record<string, string>>>({ people: {}, matters: {} })
const picker = ref<HTMLInputElement | null>(null)
let timer: ReturnType<typeof setTimeout> | undefined
let gone = false

const unsaved = computed(
  () => Object.keys(pending.value.people).length + Object.keys(pending.value.matters).length,
)
const mistakes = computed(() => current.value?.counts.problems ?? 0)
const undecided = computed(() => current.value?.counts.undecided ?? 0)
const hasMatters = computed(() => (current.value?.counts.matters ?? 0) > 0)

function show(one: DataImport | null) {
  current.value = one
  pending.value = { people: {}, matters: {} }
  acting.value = false
}

/** Run one step, with its button busy and any refusal shown above the page. */
async function step(name: typeof busy.value, work: () => Promise<void>) {
  busy.value = name
  failure.value = null
  try {
    await work()
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    busy.value = ''
  }
}

async function load() {
  const all = await listImports()
  past.value = all.filter((one) => one.status === 'imported' || one.status === 'undone')
  const open = all.find((one) => one.status === 'preview' || one.status === 'running')
  show(open ? await getImport(open.id) : null)
  if (current.value?.status === 'running') watchRun()
}

onMounted(async () => {
  try {
    await load()
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
})
onBeforeUnmount(() => {
  gone = true
  clearTimeout(timer)
})

const getTemplate = () => step('template', downloadTemplate)

function picked(event: Event) {
  const input = event.target as HTMLInputElement
  const file = input.files?.[0]
  // Cleared, so choosing the corrected file under the same name counts as a change.
  input.value = ''
  if (file) void step('upload', async () => show(await uploadImport(file)))
}

function choose(sheet: Sheet, row: number, value: string) {
  pending.value[sheet][row] = value
}

const saveChoices = () =>
  step('save', async () => {
    const decisions: Decisions = {}
    for (const sheet of ['people', 'matters'] as const) {
      decisions[sheet] = Object.fromEntries(
        Object.entries(pending.value[sheet]).map(([row, value]) => [row, decisionFrom(value)]),
      )
    }
    show(await decideRows(current.value!.id, decisions))
  })

function leaveOutMistakes() {
  for (const sheet of ['people', 'matters'] as const) {
    for (const line of current.value?.[sheet] ?? []) {
      if (line.outcome === 'problem') choose(sheet, line.row, 'skip')
    }
  }
  void saveChoices()
}

const discard = () =>
  step('discard', async () => {
    await discardImport(current.value!.id)
    show(null)
  })

const start = () =>
  step('run', async () => {
    show(await runImport(current.value!.id, acting.value))
    watchRun()
  })

function watchRun() {
  timer = setTimeout(async () => {
    try {
      const now = await getImport(current.value!.id)
      if (gone) return
      if (now.status === 'running') return watchRun()
      if (now.status === 'imported') {
        toast.add({
          severity: 'success',
          summary: 'Imported',
          detail: addedLine(now.counts),
          life: 8000,
        })
        await load()
      } else {
        show(now)
      }
    } catch {
      // A dropped connection says nothing about the import: ask again.
      if (!gone) watchRun()
    }
  }, POLL_MS)
}

function undo(one: DataImport) {
  confirm.require({
    header: 'Undo this import?',
    message: `This deletes ${addedLine(one.counts)} for good. It is refused if any of them has been changed or used since.`,
    acceptProps: { label: 'Undo the import', severity: 'danger' },
    rejectProps: { label: 'Keep it', severity: 'secondary', text: true },
    accept: () =>
      step('undo', async () => {
        await undoImport(one.id)
        toast.add({ severity: 'success', summary: 'Import undone', life: 4000 })
        await load()
      }),
  })
}

const dayOf = (iso: string) =>
  iso ? new Date(iso).toLocaleString('en-AU', { dateStyle: 'medium', timeStyle: 'short' }) : ''
</script>

<template>
  <div class="page">
    <h1>Import data</h1>
    <p class="intro">Bring in the contacts, clients and open matters your firm already has.</p>

    <Message v-if="failure" severity="error">{{ failure }}</Message>

    <Card v-if="current?.status !== 'running'">
      <template #content>
        <ol class="steps">
          <li>
            Set up your matter types, and add your staff. The template then lists them to pick from.
          </li>
          <li>Download the template and fill it in.</li>
          <li>Upload it. You see every mistake and likely duplicate before anything is saved.</li>
        </ol>
        <div class="actions">
          <Button
            label="Download the template"
            icon="pi pi-download"
            severity="secondary"
            :loading="busy === 'template'"
            @click="getTemplate"
          />
          <Button
            :label="current ? 'Upload a corrected file' : 'Upload the filled template'"
            icon="pi pi-upload"
            :loading="busy === 'upload'"
            :disabled="loading || (busy !== '' && busy !== 'upload')"
            @click="picker?.click()"
          />
          <input
            ref="picker"
            type="file"
            accept=".xlsx"
            hidden
            aria-label="The filled template"
            @change="picked"
          />
        </div>
        <Message severity="warn" class="by-hand">
          Deadlines are not imported. Enter every open deadline by hand, on its matter, before you
          rely on the calendar. Closed matters, documents, tasks, unpaid invoices and trust balances
          are not imported either.
        </Message>
      </template>
    </Card>

    <Card v-if="current?.status === 'running'">
      <template #title>Importing {{ current.originalName }}</template>
      <template #content>
        <ProgressBar mode="indeterminate" style="height: 6px" />
        <p>
          A large file can take several minutes. You can leave this page: the import carries on.
          Either everything is saved or nothing is.
        </p>
      </template>
    </Card>

    <Card v-if="current?.status === 'preview'" class="preview">
      <template #title>{{ current.originalName }}</template>
      <template #content>
        <Message v-if="current.error" severity="error">{{ current.error }}</Message>
        <p>
          <strong>Nothing is saved yet.</strong> This would add {{ addedLine(current.counts) }}.
          <span v-if="current.counts.existing">
            {{ current.counts.existing }} already here, not changed.
          </span>
          <span v-if="current.counts.skipped"> {{ current.counts.skipped }} left out. </span>
        </p>
        <Message v-if="mistakes" severity="error">
          <div class="with-button">
            <span>
              Rows with mistakes: {{ mistakes }}. Correct them in the file and upload it again, or
              leave them out.
            </span>
            <Button
              label="Leave out every row with a mistake"
              size="small"
              severity="secondary"
              :loading="busy === 'save'"
              @click="leaveOutMistakes"
            />
          </div>
        </Message>
        <Message v-if="undecided" severity="warn">
          Rows that look like a record you already have, or like another row: {{ undecided }}.
          Choose what to do with each.
        </Message>
        <ul v-if="current.notes?.length" class="notes">
          <li v-for="note in current.notes" :key="note">{{ note }}</li>
        </ul>

        <RowTable
          v-if="current.people?.length"
          title="People and organisations"
          sheet="people"
          :rows="current.people"
          :pending="pending.people"
          :disabled="busy !== ''"
          @choose="(row, value) => choose('people', row, value)"
        />
        <RowTable
          v-if="current.matters?.length"
          title="Open matters"
          sheet="matters"
          :rows="current.matters"
          :pending="pending.matters"
          :disabled="busy !== ''"
          @choose="(row, value) => choose('matters', row, value)"
        />

        <div class="finish">
          <Button
            v-if="unsaved"
            :label="`Save ${unsaved === 1 ? 'your choice' : `${unsaved} choices`} and check again`"
            icon="pi pi-check"
            :loading="busy === 'save'"
            @click="saveChoices"
          />
          <template v-else-if="current.ready">
            <label v-if="hasMatters" class="acting">
              <Checkbox v-model="acting" binary input-id="i-acting" />
              <span>
                Our firm already acts on every one of these matters. I understand that no conflict
                check is done or recorded for them here, and that each matter will say so.
              </span>
            </label>
            <Button
              label="Import"
              icon="pi pi-database"
              :loading="busy === 'run'"
              :disabled="hasMatters && !acting"
              @click="start"
            />
          </template>
          <Button
            label="Throw this preview away"
            text
            severity="secondary"
            :loading="busy === 'discard'"
            @click="discard"
          />
        </div>
      </template>
    </Card>

    <Card v-if="past.length">
      <template #title>Past imports</template>
      <template #content>
        <DataTable :value="past" data-key="id">
          <Column header="When">
            <template #body="{ data }: { data: DataImport }">{{ dayOf(data.importedAt) }}</template>
          </Column>
          <Column field="originalName" header="File" />
          <Column field="createdBy" header="By" />
          <Column header="Added">
            <template #body="{ data }: { data: DataImport }">{{ addedLine(data.counts) }}</template>
          </Column>
          <Column header="">
            <template #body="{ data }: { data: DataImport }">
              <Tag
                v-if="data.status === 'undone'"
                :value="`Undone by ${data.undoneBy}, ${dayOf(data.undoneAt)}`"
                severity="secondary"
              />
              <Button
                v-else
                label="Undo"
                icon="pi pi-undo"
                size="small"
                severity="danger"
                outlined
                :disabled="busy !== '' || current?.status === 'running'"
                @click="undo(data)"
              />
            </template>
          </Column>
        </DataTable>
      </template>
    </Card>
  </div>
</template>

<style scoped>
.page {
  display: grid;
  gap: 1rem;
  /* A wide table scrolls inside its card instead of stretching the page. */
  grid-template-columns: minmax(0, 1fr);
}
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.intro {
  margin: 0;
  color: var(--p-text-muted-color);
}
.steps {
  margin: 0 0 1rem;
  padding-left: 1.25rem;
  line-height: 1.6;
}
.actions,
.finish {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.75rem;
}
.finish {
  margin-top: 1.25rem;
}
.by-hand {
  margin-top: 1rem;
}
.preview :deep(.p-message) {
  margin-bottom: 0.75rem;
}
.with-button {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.75rem;
}
.notes {
  padding-left: 1.25rem;
  color: var(--p-text-muted-color);
}
.acting {
  display: flex;
  gap: 0.6rem;
  flex-basis: 100%;
  max-width: 46rem;
}
</style>
