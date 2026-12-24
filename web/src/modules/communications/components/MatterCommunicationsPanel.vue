<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import Button from 'primevue/button'
import Card from 'primevue/card'
import InputText from 'primevue/inputtext'
import Message from 'primevue/message'
import Paginator, { type PageState } from 'primevue/paginator'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import type { Matter } from '@/modules/matters/api'
import {
  EMAIL_FILES,
  KIND_LABELS,
  PAGE_SIZE,
  headingOf,
  iconOf,
  listCommunications,
  peopleLine,
  saveEmail,
  type Communication,
  type CommunicationKind,
} from '../api'
import CommunicationEntry from './CommunicationEntry.vue'
import CommunicationForm from './CommunicationForm.vue'

/**
 * Everything said on the matter in one list, newest first: emails saved from
 * their files, phone calls and file notes. Recording stays open on a closed
 * matter, whose client may still ring.
 */
const props = defineProps<{ matter: Matter }>()
const emit = defineEmits<{ changed: [] }>()

const auth = useAuthStore()
const canRecord = computed(() => auth.can('communications.manage'))

const entries = ref<Communication[]>([])
const total = ref(0)
const page = ref(1)
const kind = ref<CommunicationKind | 'all'>('all')
const words = ref('')
/** The words last searched for, so paging does not pick up half-typed ones. */
const searched = ref('')
const failure = ref<string | null>(null)
const openId = ref(0)

const kindOptions = [
  { label: 'Everything', value: 'all' },
  ...(Object.keys(KIND_LABELS) as CommunicationKind[]).map((k) => ({
    label: `${KIND_LABELS[k]}s`,
    value: k,
  })),
]
const isFiltered = computed(() => kind.value !== 'all' || searched.value !== '')

/** Its attachments and added files; the original email is not one of them. */
const filesOf = (c: Communication) => c.files.filter((f) => f.role !== 'original').length

let asked = 0
async function load() {
  const mine = ++asked
  failure.value = null
  try {
    const found = await listCommunications(
      props.matter.id,
      { kind: kind.value === 'all' ? '' : kind.value, q: searched.value },
      page.value,
    )
    // Only the latest question's answer: an older one may arrive after it.
    if (mine !== asked) return
    entries.value = found.items
    total.value = found.total
  } catch (e) {
    if (mine === asked) failure.value = messageOf(e)
  }
}

watch(
  () => props.matter.id,
  () => {
    page.value = 1
    kind.value = 'all'
    words.value = ''
    searched.value = ''
    openId.value = 0
    entries.value = []
    total.value = 0
    results.value = []
    close()
  },
)
watch(() => props.matter, load)

function search() {
  searched.value = words.value.trim()
  page.value = 1
  openId.value = 0
  load()
}
function turnTo(state: PageState) {
  page.value = state.page + 1
  openId.value = 0
  load()
}

// ---- recording ----------------------------------------------------------------------

const writing = ref<CommunicationKind | null>(null)
const correcting = ref<Communication | null>(null)

function start(what: CommunicationKind, old: Communication | null = null) {
  results.value = []
  correcting.value = old
  writing.value = what
}
function close() {
  writing.value = null
  correcting.value = null
}
/** Show the newest entries, with this one open if it is among them. */
function showNew(id: number) {
  kind.value = 'all'
  words.value = ''
  searched.value = ''
  page.value = 1
  openId.value = id
  // The parent reads the matter again for its timeline, and that reloads this list.
  emit('changed')
}
function recorded(entry: Communication) {
  close()
  showNew(entry.id)
}

// ---- saving emails ------------------------------------------------------------------

const picker = ref<HTMLInputElement | null>(null)
const saving = ref(false)
const results = ref<{ name: string; ok: boolean; text: string }[]>([])

/** Several at once, one after another, so one bad file does not lose the rest. */
async function saveEmails(event: Event) {
  const input = event.target as HTMLInputElement
  const files = [...(input.files ?? [])]
  input.value = ''
  if (!files.length) return

  close()
  saving.value = true
  results.value = []
  const matterId = props.matter.id
  let last = 0
  for (const file of files) {
    try {
      const entry = await saveEmail(matterId, file)
      last = entry.id
      results.value.push({ name: file.name, ok: true, text: `Saved: ${entry.subject}` })
    } catch (e) {
      results.value.push({ name: file.name, ok: false, text: messageOf(e) })
    }
  }
  saving.value = false
  if (last && matterId === props.matter.id) showNew(files.length === 1 ? last : 0)
}

load()

defineExpose({ start: (what: CommunicationKind) => start(what) })
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Emails, calls and notes</span>
        <div v-if="canRecord && !writing" class="actions">
          <Button
            label="Save email"
            size="small"
            severity="secondary"
            outlined
            title="An email saved from your mail program as a file (.eml or .msg)"
            :loading="saving"
            @click="picker?.click()"
          />
          <Button
            label="Type in an email"
            size="small"
            severity="secondary"
            outlined
            @click="start('email')"
          />
          <Button
            label="Record call"
            size="small"
            severity="secondary"
            outlined
            @click="start('call')"
          />
          <Button label="Write file note" size="small" @click="start('file_note')" />
        </div>
      </div>
    </template>
    <template #content>
      <input
        ref="picker"
        type="file"
        multiple
        hidden
        aria-label="Email files to save"
        :accept="EMAIL_FILES"
        @change="saveEmails"
      />
      <p v-if="canRecord && !writing && !total && !isFiltered" class="hint small">
        To save an email, first save it from your mail program as a file (.eml, or .msg from
        Outlook), then choose it here. Its attachments come with it.
      </p>

      <ul v-if="results.length" class="results" aria-live="polite">
        <li v-for="(r, i) in results" :key="i" :class="{ error: !r.ok }">
          <i :class="r.ok ? 'pi pi-check' : 'pi pi-times'" aria-hidden="true" />
          {{ r.name }}: {{ r.text }}
        </li>
      </ul>

      <CommunicationForm
        v-if="writing"
        :key="`${writing}-${correcting?.id ?? 0}`"
        :matter="matter"
        :kind="writing"
        :corrects="correcting"
        @saved="recorded"
        @cancel="close"
      />

      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <form v-if="total || isFiltered" class="filters" @submit.prevent="search">
        <Select
          v-model="kind"
          :options="kindOptions"
          option-label="label"
          option-value="value"
          aria-label="Show"
          size="small"
          @update:model-value="search"
        />
        <InputText
          v-model="words"
          size="small"
          maxlength="200"
          placeholder="Search words, names or addresses"
          aria-label="Search words, names or addresses"
        />
        <Button type="submit" label="Search" size="small" severity="secondary" />
      </form>

      <ul class="list">
        <li v-for="c in entries" :key="c.id">
          <button
            type="button"
            class="head"
            :aria-expanded="openId === c.id"
            @click="openId = openId === c.id ? 0 : c.id"
          >
            <i :class="iconOf[c.kind]" aria-hidden="true" />
            <span class="what">
              <span class="hint small">
                {{ c.occurredLocal }} · {{ headingOf(c) }}
                <template v-if="c.participants.length">
                  · {{ peopleLine(c.participants) }}</template
                >
              </span>
              <strong v-if="!c.withdrawnAt || !c.isHidden" :class="{ gone: c.withdrawnAt }">
                {{ c.subject }}
              </strong>
              <span v-if="openId !== c.id && c.excerpt" class="excerpt">{{ c.excerpt }}</span>
            </span>
            <span v-if="filesOf(c)" class="hint small">
              <i class="pi pi-paperclip" aria-hidden="true" /> {{ filesOf(c) }}
              <span class="p-hidden-accessible">files</span>
            </span>
            <Tag v-if="c.correctsCommunicationId" value="Correction" severity="info" />
            <Tag v-if="c.correctedById" value="Corrected" severity="secondary" />
            <Tag v-if="c.withdrawnAt" value="Withdrawn" severity="warn" />
          </button>
          <CommunicationEntry
            v-if="openId === c.id"
            :id="c.id"
            @changed="emit('changed')"
            @correct="(old) => start(old.kind, old)"
          />
        </li>
        <li v-if="!entries.length" class="hint">
          {{ isFiltered ? 'Nothing matches.' : 'Nothing recorded yet.' }}
        </li>
      </ul>

      <Paginator
        v-if="total > PAGE_SIZE"
        :rows="PAGE_SIZE"
        :total-records="total"
        :first="(page - 1) * PAGE_SIZE"
        @page="turnTo"
      />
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
.error {
  color: var(--p-red-500);
}
.row,
.filters {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
}
.filters {
  margin: 0.75rem 0 0.25rem;
}
.filters > :nth-child(2) {
  flex: 1;
  min-width: 12rem;
}
p.hint {
  margin: 0.25rem 0 0;
}
.results,
.list {
  list-style: none;
  padding: 0;
  margin: 0.5rem 0 0;
}
.list > li {
  border-bottom: 1px solid var(--p-content-border-color);
}
.list > li.hint {
  border: 0;
}
.head {
  display: flex;
  align-items: flex-start;
  gap: 0.75rem;
  width: 100%;
  padding: 0.6rem 0;
  border: 0;
  background: none;
  color: inherit;
  font: inherit;
  text-align: left;
  cursor: pointer;
}
.head:hover {
  background: var(--p-content-hover-background);
}
.what {
  flex: 1;
  min-width: 0;
  display: flex;
  flex-direction: column;
  overflow-wrap: anywhere;
}
.excerpt {
  color: var(--p-text-muted-color);
  display: -webkit-box;
  -webkit-line-clamp: 2;
  line-clamp: 2;
  -webkit-box-orient: vertical;
  overflow: hidden;
}
.gone {
  text-decoration: line-through;
}
</style>
