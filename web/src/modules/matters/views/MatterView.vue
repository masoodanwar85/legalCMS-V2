<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import AutoComplete, { type AutoCompleteCompleteEvent } from 'primevue/autocomplete'
import { useToast } from 'primevue/usetoast'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import { listStaff, type StaffMember } from '@/modules/admin/api'
import { listClassification, type ClassificationRecord } from '@/modules/setup/api'
import { listClients, listContacts, type Client, type ContactSummary } from '@/modules/clients/api'
import WallsPanel from '../components/WallsPanel.vue'
import EngagementPanel from '../components/EngagementPanel.vue'
import InstructionsPanel from '../components/InstructionsPanel.vue'
import ClosurePanel from '../components/ClosurePanel.vue'
import RecordsPanel from '../components/RecordsPanel.vue'
import MatterTasksPanel from '@/modules/workflow/components/MatterTasksPanel.vue'
import MatterDeadlinesPanel from '@/modules/calendar/components/MatterDeadlinesPanel.vue'
import MatterProceedingsPanel from '@/modules/calendar/components/MatterProceedingsPanel.vue'
import MatterCommunicationsPanel from '@/modules/communications/components/MatterCommunicationsPanel.vue'
import MatterDocumentsPanel from '@/modules/documents/components/MatterDocumentsPanel.vue'
import MatterBillingPanel from '@/modules/billing/components/MatterBillingPanel.vue'
import MatterCostsPanel from '@/modules/billing/components/MatterCostsPanel.vue'
import MatterTrustPanel from '@/modules/trust/components/MatterTrustPanel.vue'
import MatterEstatePanel from '@/modules/estates/components/MatterEstatePanel.vue'
import {
  PARTICIPANT_ROLES,
  STATUSES,
  TEAM_ROLES,
  addMatterClient,
  addNote,
  addParticipant,
  addRelatedMatter,
  addTeamMember,
  changeTeamRole,
  choicesOf,
  displayValue,
  getMatter,
  headlineOf,
  labelOf,
  listMatters,
  listSetup,
  listTimeline,
  removeMatterClient,
  removeParticipant,
  removeRelatedMatter,
  removeTeamMember,
  severityOfStatus,
  stagesFor,
  updateMatter,
  type Matter,
  type MatterGroup,
  type MatterHeadline,
  type MatterInput,
  type MatterSummary,
  type ParticipantRole,
  type Stage,
  type TeamRole,
  type TimelineEntry,
} from '../api'

/**
 * The matter workspace: details and custom fields, clients, the firm's
 * team, other participants, linked matters, engagements and instructions,
 * closing, the timeline, and (for matters.walls) the ethical wall.
 */
const props = defineProps<{ id: string }>()

const auth = useAuthStore()
const router = useRouter()
const toast = useToast()

const canManage = computed(() => auth.can('matters.manage'))
const canWall = computed(() => auth.can('matters.walls'))

const matter = ref<Matter | null>(null)
const loading = ref(false)
const failure = ref<string | null>(null)

// Pick lists, each loaded only when the user may read it.
const stages = ref<Stage[]>([])
const groups = ref<MatterGroup[]>([])
const types = ref<ClassificationRecord[]>([])
const staff = ref<StaffMember[]>([])

const option = (value: string) => ({ label: labelOf(value), value })
// Closing and reopening are done from the Closing card.
const statusOptions = STATUSES.filter((s) => s !== 'closed').map(option)
const teamRoleOptions = TEAM_ROLES.map(option)
const participantRoleOptions = PARTICIPANT_ROLES.map(option)

// ---- loading ------------------------------------------------------------------------

async function loadLists() {
  const setup = auth.can('setup.view')
  const [stageList, groupList, typeList, staffPage] = await Promise.all([
    setup ? listSetup<Stage>('matter-stages') : Promise.resolve([]),
    setup ? listSetup<MatterGroup>('matter-groups') : Promise.resolve([]),
    setup ? listClassification('matter-types') : Promise.resolve([]),
    auth.can('staff.view') ? listStaff(1, 100) : Promise.resolve(null),
  ])
  stages.value = stageList
  groups.value = groupList
  types.value = typeList
  staff.value = staffPage?.items ?? []
}

async function load() {
  loading.value = true
  failure.value = null
  try {
    const [found] = await Promise.all([getMatter(Number(props.id)), loadLists()])
    show(found)
  } catch (e) {
    failure.value = messageOf(e)
    matter.value = null
  } finally {
    loading.value = false
  }
}

async function reload() {
  if (!matter.value) return
  show(await getMatter(matter.value.id))
}

watch(() => props.id, load, { immediate: true })

// ---- details --------------------------------------------------------------------------

const form = reactive({
  title: '',
  description: '',
  status: 'open' as Matter['status'],
  stageId: '' as number | '',
  matterTypeId: '' as number | '',
  matterGroupId: '' as number | '',
  openedOn: '',
  customFields: {} as Record<string, string>,
})
const errors = ref<Record<string, string>>({})
const saving = ref(false)
const timeline = ref<TimelineEntry[]>([])
const timelineTotal = ref(0)

function show(found: Matter) {
  matter.value = found
  form.title = found.title
  form.description = found.description
  form.status = found.status
  form.stageId = found.stageId
  form.matterTypeId = found.matterTypeId
  form.matterGroupId = found.matterGroupId
  form.openedOn = found.openedOn
  form.customFields = Object.fromEntries(found.customFields.map((f) => [f.fieldKey, f.value]))
  timeline.value = found.timeline
  timelineTotal.value = found.timeline.length
}

const stageOptions = computed(() => stagesFor(stages.value, form.matterTypeId))

async function save() {
  if (!matter.value) return
  saving.value = true
  errors.value = {}
  const input: MatterInput = {
    title: form.title,
    description: form.description,
    status: form.status,
    openedOn: form.openedOn,
    customFields: form.customFields,
    version: matter.value.version,
  }
  // Only send pick lists the user could see, so nothing is cleared by accident.
  if (auth.can('setup.view')) {
    input.stageId = form.stageId || 0
    input.matterTypeId = form.matterTypeId || 0
    input.matterGroupId = form.matterGroupId || 0
  }
  try {
    show(await updateMatter(matter.value.id, input))
    toast.add({ severity: 'success', summary: 'Saved', life: 2500 })
  } catch (e) {
    if (isStale(e)) {
      failure.value = 'Someone else changed this matter. It has been reloaded.'
      await reload()
    } else {
      errors.value = fieldErrorsOf(e)
      failure.value = messageOf(e)
    }
  } finally {
    saving.value = false
  }
}

// ---- links and people: one runner for the small changes -------------------------------

const linkError = ref<string | null>(null)
const working = ref(false)

async function change(step: () => Promise<unknown>) {
  working.value = true
  linkError.value = null
  try {
    await step()
    await reload()
  } catch (e) {
    linkError.value = messageOf(e)
  } finally {
    working.value = false
  }
}

// Clients
const clientPick = ref<Client | string | null>(null)
const clientSuggestions = ref<Client[]>([])
async function searchClients(event: AutoCompleteCompleteEvent) {
  try {
    clientSuggestions.value = (await listClients({ q: event.query, status: 'active' }, 1, 10)).items
  } catch {
    clientSuggestions.value = []
  }
}
const clientLabel = (c: Client) => `${c.contactName ?? ''} (${c.clientNumber})`
const addClient = () =>
  change(async () => {
    if (!matter.value || !clientPick.value || typeof clientPick.value !== 'object') return
    await addMatterClient(matter.value.id, clientPick.value.id)
    clientPick.value = null
  })

// Team
const teamPick = ref<number | ''>('')
const teamRole = ref<TeamRole>('lawyer')
const staffOptions = computed(() =>
  staff.value
    .filter((s) => s.status === 'active' && !matter.value?.team.some((t) => t.staffId === s.id))
    .map((s) => ({ label: s.displayName, value: s.id })),
)
const addTeam = () =>
  change(async () => {
    if (!matter.value || !teamPick.value) return
    await addTeamMember(matter.value.id, teamPick.value, teamRole.value)
    teamPick.value = ''
  })

// Participants
const contactPick = ref<ContactSummary | string | null>(null)
const contactSuggestions = ref<ContactSummary[]>([])
const participantRole = ref<ParticipantRole>('other_party')
const participantReference = ref('')
async function searchContacts(event: AutoCompleteCompleteEvent) {
  try {
    contactSuggestions.value = (
      await listContacts({ q: event.query, status: 'active' }, 1, 10)
    ).items
  } catch {
    contactSuggestions.value = []
  }
}
const addOther = () =>
  change(async () => {
    if (!matter.value || !contactPick.value || typeof contactPick.value !== 'object') return
    await addParticipant({
      matterId: matter.value.id,
      contactId: contactPick.value.id,
      role: participantRole.value,
      reference: participantReference.value,
    })
    contactPick.value = null
    participantReference.value = ''
  })

// Linked matters: parent and related
const matterPick = ref<MatterSummary | string | null>(null)
const matterSuggestions = ref<MatterSummary[]>([])
const relatedNote = ref('')
async function searchMatters(event: AutoCompleteCompleteEvent) {
  try {
    const found = (await listMatters({ q: event.query, status: '' }, 1, 10)).items
    matterSuggestions.value = found.filter((m) => m.id !== matter.value?.id)
  } catch {
    matterSuggestions.value = []
  }
}
const pickedMatter = () =>
  matterPick.value && typeof matterPick.value === 'object' ? matterPick.value : null
const addRelated = () =>
  change(async () => {
    const picked = pickedMatter()
    if (!matter.value || !picked) return
    await addRelatedMatter(matter.value.id, picked.id, relatedNote.value)
    matterPick.value = null
    relatedNote.value = ''
  })
const setParent = (parentId: number) =>
  change(async () => {
    if (!matter.value) return
    await updateMatter(matter.value.id, {
      parentMatterId: parentId,
      version: matter.value.version,
    })
    matterPick.value = null
  })

// Timeline
const note = reactive({ summary: '', body: '' })
const noteError = ref<string | null>(null)
async function saveNote() {
  if (!matter.value) return
  noteError.value = null
  try {
    await addNote(matter.value.id, note.summary, note.body)
    note.summary = ''
    note.body = ''
    await reload()
  } catch (e) {
    noteError.value = messageOf(e)
  }
}
async function moreTimeline() {
  if (!matter.value) return
  const next = await listTimeline(matter.value.id, Math.floor(timeline.value.length / 20) + 1, 20)
  const seen = new Set(timeline.value.map((t) => t.id))
  timeline.value.push(...next.items.filter((t) => !seen.has(t.id)))
  timelineTotal.value = next.meta.total
}
const hasMore = computed(
  () => timeline.value.length >= 20 && timeline.value.length < Math.max(timelineTotal.value, 21),
)

/** The parent matter, when there is one the user may see. */
const parent = computed(() =>
  matter.value && 'id' in matter.value.parent ? (matter.value.parent as MatterHeadline) : null,
)

const goTo = (id: number) => router.push({ name: 'matter', params: { id } })
</script>

<template>
  <div class="page">
    <header class="head">
      <div class="title">
        <Button
          icon="pi pi-arrow-left"
          text
          aria-label="Back to matters"
          @click="router.push({ name: 'matters' })"
        />
        <h1 v-if="matter">{{ headlineOf(matter) }}</h1>
        <Tag
          v-if="matter"
          :value="labelOf(matter.status)"
          :severity="severityOfStatus[matter.status]"
        />
        <Tag v-if="matter?.restricted" value="Restricted" icon="pi pi-lock" severity="danger" />
        <Tag
          v-if="matter?.origin === 'import'"
          value="Imported, no conflict check recorded here"
          severity="warn"
        />
      </div>
      <div v-if="matter" class="hint">
        {{ [matter.areaName, matter.typeName, matter.stageName].filter(Boolean).join(' · ') }}
      </div>
    </header>

    <Message v-if="failure" severity="error">{{ failure }}</Message>
    <Message v-if="linkError" severity="error" @close="linkError = null">{{ linkError }}</Message>

    <div v-if="matter && !loading" class="layout">
      <div class="main">
        <Card>
          <template #title>Details</template>
          <template #content>
            <form class="grid" @submit.prevent="save">
              <label class="wide">
                Title
                <InputText
                  v-model="form.title"
                  maxlength="255"
                  :disabled="!canManage"
                  :invalid="!!errors.title"
                />
                <small v-if="errors.title" class="error">{{ errors.title }}</small>
              </label>
              <label class="wide">
                Description
                <Textarea v-model="form.description" rows="3" auto-resize :disabled="!canManage" />
              </label>
              <div v-if="matter.status === 'closed'" class="readout">
                Status
                <strong>Closed</strong>
              </div>
              <label v-else>
                Status
                <Select
                  v-model="form.status"
                  :options="statusOptions"
                  option-label="label"
                  option-value="value"
                  :disabled="!canManage"
                  :invalid="!!errors.status"
                />
                <small v-if="errors.status" class="error">{{ errors.status }}</small>
              </label>
              <label v-if="auth.can('setup.view')">
                Matter type
                <Select
                  v-model="form.matterTypeId"
                  :options="types"
                  option-label="name"
                  option-value="id"
                  show-clear
                  placeholder="None"
                  :disabled="!canManage"
                  :invalid="!!errors.matterTypeId"
                />
                <small v-if="errors.matterTypeId" class="error">{{ errors.matterTypeId }}</small>
              </label>
              <label v-if="auth.can('setup.view')">
                Stage
                <Select
                  v-model="form.stageId"
                  :options="stageOptions"
                  option-label="name"
                  option-value="id"
                  show-clear
                  placeholder="None"
                  :disabled="!canManage"
                  :invalid="!!errors.stageId"
                />
                <small v-if="errors.stageId" class="error">{{ errors.stageId }}</small>
              </label>
              <label v-if="auth.can('setup.view')">
                Group
                <Select
                  v-model="form.matterGroupId"
                  :options="groups"
                  option-label="name"
                  option-value="id"
                  show-clear
                  placeholder="None"
                  :disabled="!canManage"
                />
              </label>
              <label>
                Opened on
                <InputText v-model="form.openedOn" type="date" :disabled="!canManage" />
              </label>
              <div v-if="matter.closedOn" class="readout">
                Closed on
                <strong>{{ matter.closedOn }}</strong>
              </div>

              <template v-for="f in matter.customFields" :key="f.fieldId">
                <label v-if="canManage">
                  {{ f.label }}<span v-if="f.isRequired"> *</span>
                  <Select
                    v-if="f.fieldType === 'choice'"
                    v-model="form.customFields[f.fieldKey]"
                    :options="choicesOf(f)"
                    show-clear
                  />
                  <Select
                    v-else-if="f.fieldType === 'yes_no'"
                    v-model="form.customFields[f.fieldKey]"
                    :options="[
                      { label: 'Yes', value: 'yes' },
                      { label: 'No', value: 'no' },
                    ]"
                    option-label="label"
                    option-value="value"
                    show-clear
                  />
                  <InputText
                    v-else
                    v-model="form.customFields[f.fieldKey]"
                    :type="
                      f.fieldType === 'date' ? 'date' : f.fieldType === 'number' ? 'number' : 'text'
                    "
                  />
                </label>
                <div v-else class="readout">
                  {{ f.label }}
                  <strong>{{ displayValue(f) }}</strong>
                </div>
              </template>
              <small v-if="errors.customFields" class="error wide">{{ errors.customFields }}</small>

              <div v-if="canManage" class="wide">
                <Button type="submit" label="Save" :loading="saving" />
              </div>
            </form>
          </template>
        </Card>

        <EngagementPanel :matter="matter" @changed="reload" />

        <InstructionsPanel :matter="matter" @changed="reload" />

        <MatterCommunicationsPanel
          v-if="auth.can('communications.view')"
          :matter="matter"
          @changed="reload"
        />

        <MatterTasksPanel v-if="auth.can('tasks.view')" :matter="matter" @changed="reload" />

        <MatterDeadlinesPanel v-if="auth.can('calendar.view')" :matter="matter" />

        <MatterProceedingsPanel v-if="auth.can('proceedings.view')" :matter="matter" />

        <MatterDocumentsPanel v-if="auth.can('documents.view')" :matter="matter" />

        <MatterBillingPanel v-if="auth.can('billing.view')" :matter="matter" />

        <MatterCostsPanel v-if="auth.can('billing.view')" :matter="matter" />

        <MatterTrustPanel v-if="auth.can('trust.view')" :matter="matter" />

        <MatterEstatePanel v-if="auth.can('estates.view')" :matter="matter" @changed="reload" />

        <ClosurePanel :matter="matter" @changed="reload" />

        <RecordsPanel :matter="matter" @changed="reload" />

        <Card>
          <template #title>Timeline</template>
          <template #content>
            <form v-if="canManage" class="stack" @submit.prevent="saveNote">
              <InputText v-model="note.summary" placeholder="Add a note" aria-label="Note" />
              <Textarea
                v-if="note.summary"
                v-model="note.body"
                rows="2"
                auto-resize
                placeholder="More detail (optional)"
              />
              <Message v-if="noteError" severity="error">{{ noteError }}</Message>
              <Button
                v-if="note.summary"
                type="submit"
                label="Add note"
                size="small"
                severity="secondary"
              />
            </form>
            <ul class="timeline">
              <li v-for="t in timeline" :key="t.id">
                <div class="when">
                  {{ t.occurredAt.slice(0, 16).replace('T', ' ') }}
                  <Tag :value="labelOf(t.kind)" severity="secondary" />
                </div>
                <div>
                  <strong>{{ t.summary }}</strong>
                  <span class="hint"> · {{ t.userName }}</span>
                </div>
                <div v-if="t.body" class="body">{{ t.body }}</div>
              </li>
            </ul>
            <Button
              v-if="hasMore"
              label="Show older entries"
              text
              size="small"
              @click="moreTimeline"
            />
          </template>
        </Card>
      </div>

      <aside class="side">
        <Card>
          <template #title>Clients</template>
          <template #content>
            <ul class="list">
              <li v-for="c in matter.clients" :key="c.id">
                <RouterLink :to="{ name: 'contact', params: { id: c.contactId } }">{{
                  c.name
                }}</RouterLink>
                <span class="hint">{{ c.clientNumber }}</span>
                <Tag v-if="c.isPrimary" value="Primary" severity="info" />
                <Button
                  v-if="canManage && matter.clients.length > 1"
                  icon="pi pi-times"
                  text
                  size="small"
                  severity="danger"
                  :aria-label="`Remove ${c.name}`"
                  @click="change(() => removeMatterClient(c.id))"
                />
              </li>
            </ul>
            <form
              v-if="canManage && auth.can('clients.view')"
              class="stack"
              @submit.prevent="addClient"
            >
              <AutoComplete
                v-model="clientPick"
                :suggestions="clientSuggestions"
                :option-label="clientLabel"
                placeholder="Search clients"
                aria-label="Client"
                @complete="searchClients"
              />
              <Button type="submit" label="Add client" size="small" :loading="working" />
            </form>
          </template>
        </Card>

        <Card>
          <template #title>Team</template>
          <template #content>
            <ul class="list">
              <li v-for="t in matter.team" :key="t.id">
                <strong>{{ t.name }}</strong>
                <Select
                  v-if="canManage"
                  :model-value="t.role"
                  :options="teamRoleOptions"
                  option-label="label"
                  option-value="value"
                  size="small"
                  :aria-label="`Role of ${t.name}`"
                  @update:model-value="(role: TeamRole) => change(() => changeTeamRole(t.id, role))"
                />
                <span v-else class="hint">{{ labelOf(t.role) }}</span>
                <Button
                  v-if="canManage"
                  icon="pi pi-times"
                  text
                  size="small"
                  severity="danger"
                  :aria-label="`Remove ${t.name}`"
                  @click="change(() => removeTeamMember(t.id))"
                />
              </li>
              <li v-if="!matter.team.length" class="hint">Nobody yet.</li>
            </ul>
            <form v-if="canManage && staffOptions.length" class="stack" @submit.prevent="addTeam">
              <Select
                v-model="teamPick"
                :options="staffOptions"
                option-label="label"
                option-value="value"
                filter
                placeholder="Staff member"
                aria-label="Staff member"
              />
              <Select
                v-model="teamRole"
                :options="teamRoleOptions"
                option-label="label"
                option-value="value"
                aria-label="Role"
              />
              <Button
                type="submit"
                label="Add to team"
                size="small"
                :disabled="!teamPick"
                :loading="working"
              />
            </form>
          </template>
        </Card>

        <Card>
          <template #title>Other people</template>
          <template #content>
            <ul class="list">
              <li v-for="p in matter.participants" :key="p.id">
                <RouterLink :to="{ name: 'contact', params: { id: p.contactId } }">{{
                  p.name
                }}</RouterLink>
                <span class="hint">{{ labelOf(p.role) }}</span>
                <span v-if="p.reference" class="hint">ref {{ p.reference }}</span>
                <Button
                  v-if="canManage"
                  icon="pi pi-times"
                  text
                  size="small"
                  severity="danger"
                  :aria-label="`Remove ${p.name}`"
                  @click="change(() => removeParticipant(p.id))"
                />
              </li>
              <li v-if="!matter.participants.length" class="hint">None.</li>
            </ul>
            <form
              v-if="canManage && auth.can('contacts.view')"
              class="stack"
              @submit.prevent="addOther"
            >
              <AutoComplete
                v-model="contactPick"
                :suggestions="contactSuggestions"
                option-label="displayName"
                placeholder="Search contacts"
                aria-label="Contact"
                @complete="searchContacts"
              />
              <Select
                v-model="participantRole"
                :options="participantRoleOptions"
                option-label="label"
                option-value="value"
                aria-label="Role"
              />
              <InputText
                v-model="participantReference"
                placeholder="Their reference"
                aria-label="Reference"
              />
              <Button type="submit" label="Add person" size="small" :loading="working" />
            </form>
          </template>
        </Card>

        <Card>
          <template #title>Linked matters</template>
          <template #content>
            <ul class="list">
              <li v-if="parent">
                <span class="hint">Part of</span>
                <a href="#" @click.prevent="goTo(parent.id)">{{ headlineOf(parent) }}</a>
                <Button
                  v-if="canManage"
                  icon="pi pi-times"
                  text
                  size="small"
                  severity="danger"
                  aria-label="Detach from parent"
                  @click="setParent(0)"
                />
              </li>
              <li v-for="c in matter.children" :key="`c${c.id}`">
                <span class="hint">Sub-matter</span>
                <a href="#" @click.prevent="goTo(c.id)">{{ headlineOf(c) }}</a>
              </li>
              <li v-for="r in matter.related" :key="`r${r.linkId}`">
                <span class="hint">Related</span>
                <a href="#" @click.prevent="goTo(r.id)">{{ headlineOf(r) }}</a>
                <span v-if="r.note" class="hint">{{ r.note }}</span>
                <Button
                  v-if="canManage"
                  icon="pi pi-times"
                  text
                  size="small"
                  severity="danger"
                  aria-label="Remove link"
                  @click="change(() => removeRelatedMatter(r.linkId))"
                />
              </li>
              <li v-if="!parent && !matter.children.length && !matter.related.length" class="hint">
                None.
              </li>
            </ul>
            <form v-if="canManage" class="stack" @submit.prevent="addRelated">
              <AutoComplete
                v-model="matterPick"
                :suggestions="matterSuggestions"
                :option-label="headlineOf"
                placeholder="Search matters"
                aria-label="Matter"
                @complete="searchMatters"
              />
              <InputText v-model="relatedNote" placeholder="Note (optional)" aria-label="Note" />
              <div class="row">
                <Button type="submit" label="Link as related" size="small" :loading="working" />
                <Button
                  label="Make it the parent"
                  size="small"
                  severity="secondary"
                  outlined
                  :disabled="!pickedMatter()"
                  @click="setParent(pickedMatter()?.id ?? 0)"
                />
              </div>
            </form>
          </template>
        </Card>

        <WallsPanel v-if="canWall" :matter="matter" @changed="reload" />
      </aside>
    </div>
  </div>
</template>

<style scoped>
.head .title {
  display: flex;
  align-items: center;
  gap: 0.5rem;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.hint {
  color: var(--p-text-muted-color);
}
.layout {
  display: grid;
  grid-template-columns: minmax(0, 1fr);
  gap: 1rem;
  margin-top: 1rem;
}
.main {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}
.side {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(22rem, 1fr));
  gap: 1rem;
  align-items: start;
}
.grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(18rem, 1fr));
  gap: 1rem;
}
.grid label,
.readout {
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
.stack {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  margin-top: 0.75rem;
}
.row {
  display: flex;
  gap: 0.5rem;
  flex-wrap: wrap;
}
.list {
  list-style: none;
  padding: 0;
  margin: 0;
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
.list li {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
}
.timeline {
  list-style: none;
  padding: 0;
  margin: 1rem 0 0;
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}
.timeline .when {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  font-size: 0.85rem;
  color: var(--p-text-muted-color);
}
.timeline .body {
  white-space: pre-wrap;
}
</style>
