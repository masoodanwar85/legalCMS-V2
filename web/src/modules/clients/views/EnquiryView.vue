<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import InputNumber from 'primevue/inputnumber'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useToast } from 'primevue/usetoast'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import {
  CONSENT_METHODS,
  OUTCOMES,
  PARTY_ROLES,
  SOURCES,
  actOnEnquiry,
  addConsultation,
  blankParty,
  createEnquiry,
  currentCheck,
  decideConflictCheck,
  deleteConsultation,
  getEnquiry,
  labelOf,
  labelOfReason,
  linkParty,
  matchesByParty,
  mayBeClients,
  nameOfParty,
  nextStep,
  partyFor,
  recordConsent,
  runConflictCheck,
  updateEnquiry,
  withCurrentLinks,
  type ConflictMatch,
  type DecisionOutcome,
  type Enquiry,
  type EnquiryAction,
  type Party,
} from '../intake'

/**
 * One enquiry: its parties, the conflict check and the lawyer's decision,
 * consultations, and the way through to accepted and converted. Without an
 * id it takes a new enquiry, then moves to its page.
 */
const props = defineProps<{ id?: string }>()

const auth = useAuthStore()
const router = useRouter()
const toast = useToast()

const canManage = computed(() => auth.can('intake.manage'))
const canDecide = computed(() => auth.can('conflicts.decide'))
const canOpenMatter = computed(() => auth.can('matters.manage'))

/** A matter is opened from here; its form fills in from this enquiry. */
function openMatter() {
  if (enquiry.value) router.push({ name: 'matter-new', query: { enquiryId: enquiry.value.id } })
}

const enquiry = ref<Enquiry | null>(null)
const isNew = computed(() => !props.id)
const loading = ref(false)
const saving = ref(false)
const failure = ref<string | null>(null)
const formError = ref<string | null>(null)
const fieldErrors = ref<Record<string, string>>({})

const editable = computed(
  () =>
    canManage.value &&
    (isNew.value || enquiry.value?.status === 'open' || enquiry.value?.status === 'accepted'),
)
const check = computed(() => (enquiry.value ? currentCheck(enquiry.value) : null))
const supersededCount = computed(
  () => enquiry.value?.conflictChecks.filter((c) => c.status === 'superseded').length ?? 0,
)

const options = (values: readonly string[]) =>
  values.map((value) => ({ value, label: labelOf(value) }))
const sourceOptions = options(SOURCES)
const roleOptions = options(PARTY_ROLES)
const kindOptions = [
  { label: 'Person', value: 'individual' },
  { label: 'Organisation', value: 'organisation' },
]
const outcomeOptions = options(OUTCOMES)
const consentOptions = options(CONSENT_METHODS)

// ---- form -----------------------------------------------------------------------

const form = ref({
  receivedAt: '',
  source: 'phone',
  summary: '',
  urgentDate: '',
  urgentNote: '',
})
const parties = ref<Party[]>([blankParty()])

function fill(record: Enquiry) {
  form.value = {
    receivedAt: record.receivedAt.slice(0, 16),
    source: record.source,
    summary: record.summary,
    urgentDate: record.urgentDate,
    urgentNote: record.urgentNote,
  }
  parties.value = record.parties.map((p) => ({ ...p }))
}

async function load() {
  if (!props.id) {
    enquiry.value = null
    parties.value = [blankParty()]
    return
  }
  loading.value = true
  failure.value = null
  try {
    enquiry.value = await getEnquiry(Number(props.id))
    fill(enquiry.value)
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

watch(() => props.id, load, { immediate: true })

function partiesChanged(): boolean {
  if (!enquiry.value) return true
  const strip = (list: Party[]) =>
    JSON.stringify(
      list.map((p) => [
        p.role,
        p.kind,
        p.givenNames,
        p.familyName,
        p.organisationName,
        p.email,
        p.phone,
        p.dateOfBirth,
        p.abn,
        p.contactId,
      ]),
    )
  return strip(parties.value) !== strip(enquiry.value.parties)
}

async function save() {
  saving.value = true
  formError.value = null
  fieldErrors.value = {}
  try {
    parties.value = withCurrentLinks(parties.value, enquiry.value?.parties ?? [])
    const input = { ...form.value, parties: parties.value }
    if (!enquiry.value) {
      const created = await createEnquiry(input)
      toast.add({ severity: 'success', summary: 'Enquiry taken', life: 3000 })
      router.replace({ name: 'enquiry', params: { id: created.id } })
      return
    }
    const changesParties = partiesChanged()
    enquiry.value = await updateEnquiry(enquiry.value.id, {
      ...form.value,
      ...(changesParties ? { parties: parties.value } : {}),
      version: enquiry.value.version,
    })
    fill(enquiry.value)
    toast.add({
      severity: 'success',
      summary: 'Saved',
      detail: changesParties ? 'The parties changed, so run a new conflict check.' : undefined,
      life: 4000,
    })
  } catch (e) {
    if (isStale(e)) {
      toast.add({ severity: 'warn', summary: 'Not saved', detail: messageOf(e), life: 6000 })
      await load()
      return
    }
    formError.value = messageOf(e)
    fieldErrors.value = fieldErrorsOf(e)
  } finally {
    saving.value = false
  }
}

// ---- conflict check ---------------------------------------------------------------

const decision = ref<{ outcome: DecisionOutcome; reasons: string }>({
  outcome: 'no_conflict',
  reasons: '',
})
const consent = ref({
  givenBy: '',
  givenOn: '',
  consentMethod: 'written',
  reference: '',
  notes: '',
})
const checkError = ref<string | null>(null)
const working = ref(false)

async function step(run: () => Promise<unknown>, done: string) {
  working.value = true
  checkError.value = null
  try {
    await run()
    toast.add({ severity: 'success', summary: done, life: 3000 })
    await load()
  } catch (e) {
    checkError.value = messageOf(e)
  } finally {
    working.value = false
  }
}

const runCheck = () =>
  enquiry.value && step(() => runConflictCheck(enquiry.value!.id), 'Conflict check run')

function decide() {
  if (!check.value) return
  const id = check.value.id
  step(() => decideConflictCheck(id, decision.value), 'Decision recorded').then(() => {
    decision.value.reasons = ''
  })
}

function addConsent() {
  if (!check.value) return
  const id = check.value.id
  step(() => recordConsent(id, consent.value), 'Consent recorded').then(() => {
    consent.value = { givenBy: '', givenOn: '', consentMethod: 'written', reference: '', notes: '' }
  })
}

// ---- returning clients --------------------------------------------------------------

const unanswered = computed(() => (enquiry.value ? mayBeClients(enquiry.value) : []))
const linkable = (match: ConflictMatch) =>
  enquiry.value ? partyFor(enquiry.value.parties, match) : null
const isLinked = (match: ConflictMatch) => linkable(match)?.contactId === match.contactId

/** Anything typed in the form and not yet saved is kept. */
async function link(match: ConflictMatch, contactId: number | null) {
  const party = linkable(match)
  if (!enquiry.value || !party?.id) return
  working.value = true
  checkError.value = null
  try {
    enquiry.value = await linkParty(enquiry.value.id, {
      partyId: party.id,
      contactId,
      version: enquiry.value.version,
    })
    const typed = parties.value.find((p) => p.id === party.id)
    if (typed) typed.contactId = contactId ?? ''
  } catch (e) {
    checkError.value = messageOf(e)
    if (isStale(e)) await load()
  } finally {
    working.value = false
  }
}

// ---- moving the enquiry on ---------------------------------------------------------

const outcomeReason = ref('')
const actionError = ref<string | null>(null)

async function act(action: EnquiryAction) {
  if (!enquiry.value) return
  working.value = true
  actionError.value = null
  try {
    enquiry.value = await actOnEnquiry(enquiry.value.id, action, {
      version: enquiry.value.version,
      outcomeReason: outcomeReason.value,
    })
    fill(enquiry.value)
    outcomeReason.value = ''
  } catch (e) {
    actionError.value = messageOf(e)
    if (isStale(e)) await load()
  } finally {
    working.value = false
  }
}

// ---- consultations -------------------------------------------------------------------

const meeting = ref<{ heldAt: string; durationMinutes: number | null; notes: string }>({
  heldAt: '',
  durationMinutes: null,
  notes: '',
})
const meetingError = ref<string | null>(null)

async function addMeeting() {
  if (!enquiry.value) return
  meetingError.value = null
  try {
    await addConsultation({
      enquiryId: enquiry.value.id,
      heldAt: meeting.value.heldAt,
      durationMinutes: meeting.value.durationMinutes ?? '',
      notes: meeting.value.notes,
    })
    meeting.value = { heldAt: '', durationMinutes: null, notes: '' }
    await load()
  } catch (e) {
    meetingError.value = messageOf(e)
  }
}

async function removeMeeting(id: number) {
  try {
    await deleteConsultation(id)
    await load()
  } catch (e) {
    toast.add({ severity: 'error', summary: 'Not removed', detail: messageOf(e), life: 6000 })
  }
}
</script>

<template>
  <div class="page">
    <header class="head">
      <div class="title">
        <Button
          icon="pi pi-arrow-left"
          text
          aria-label="Back to enquiries"
          @click="router.push({ name: 'enquiries' })"
        />
        <h1>{{ isNew ? 'New enquiry' : 'Enquiry' }}</h1>
        <Tag v-if="enquiry" :value="labelOf(enquiry.status)" />
      </div>
    </header>

    <Message v-if="failure" severity="error">{{ failure }}</Message>
    <Message v-if="enquiry" severity="info" :closable="false">{{ nextStep(enquiry) }}</Message>

    <div v-if="!loading && (isNew || enquiry)" class="layout">
      <div class="main">
        <Card>
          <template #title>Details</template>
          <template #content>
            <form class="grid" @submit.prevent="save">
              <label>
                Received
                <InputText v-model="form.receivedAt" type="datetime-local" :disabled="!editable" />
                <small v-if="fieldErrors.receivedAt" class="error">{{
                  fieldErrors.receivedAt
                }}</small>
              </label>
              <label>
                Source
                <Select
                  v-model="form.source"
                  :options="sourceOptions"
                  option-label="label"
                  option-value="value"
                  :disabled="!editable"
                />
              </label>
              <label class="wide">
                Summary
                <Textarea v-model="form.summary" rows="3" auto-resize :disabled="!editable" />
              </label>
              <label>
                Urgent by
                <InputText v-model="form.urgentDate" type="date" :disabled="!editable" />
                <small v-if="fieldErrors.urgentDate" class="error">{{
                  fieldErrors.urgentDate
                }}</small>
              </label>
              <label>
                Why urgent
                <InputText
                  v-model="form.urgentNote"
                  placeholder="e.g. limitation date"
                  :disabled="!editable"
                />
              </label>

              <h3 class="wide">Parties</h3>
              <p class="wide hint">
                Names, emails and phones as given. They are checked for conflicts before anyone
                becomes a client.
              </p>
              <div v-for="(party, index) in parties" :key="index" class="party wide">
                <Select
                  v-model="party.role"
                  :options="roleOptions"
                  option-label="label"
                  option-value="value"
                  aria-label="Role"
                  :disabled="!editable"
                />
                <Select
                  v-model="party.kind"
                  :options="kindOptions"
                  option-label="label"
                  option-value="value"
                  aria-label="Kind"
                  :disabled="!editable"
                />
                <template v-if="party.kind === 'organisation'">
                  <InputText
                    v-model="party.organisationName"
                    placeholder="Organisation name"
                    :disabled="!editable"
                  />
                  <InputText v-model="party.abn" placeholder="ABN" :disabled="!editable" />
                </template>
                <template v-else>
                  <InputText
                    v-model="party.givenNames"
                    placeholder="Given names"
                    :disabled="!editable"
                  />
                  <InputText
                    v-model="party.familyName"
                    placeholder="Family name"
                    :disabled="!editable"
                  />
                </template>
                <InputText v-model="party.email" placeholder="Email" :disabled="!editable" />
                <InputText v-model="party.phone" placeholder="Phone" :disabled="!editable" />
                <RouterLink
                  v-if="party.clientId"
                  :to="{ name: 'contact', params: { id: party.contactId } }"
                  class="client-link"
                >
                  Client
                </RouterLink>
                <Button
                  v-else-if="editable && parties.length > 1"
                  icon="pi pi-times"
                  text
                  severity="danger"
                  aria-label="Remove party"
                  @click="parties.splice(index, 1)"
                />
              </div>
              <small v-if="fieldErrors.parties" class="error wide">{{ fieldErrors.parties }}</small>
              <div v-if="editable" class="wide">
                <Button
                  label="Add party"
                  icon="pi pi-plus"
                  text
                  @click="
                    parties.push(blankParty(parties.length ? 'other_party' : 'prospective_client'))
                  "
                />
              </div>

              <Message v-if="formError" severity="error" class="wide">{{ formError }}</Message>
              <div v-if="editable" class="wide">
                <Button type="submit" :label="isNew ? 'Take enquiry' : 'Save'" :loading="saving" />
              </div>
            </form>
          </template>
        </Card>

        <Card v-if="enquiry">
          <template #title>Conflict check</template>
          <template #content>
            <p v-if="supersededCount" class="hint">
              {{ supersededCount }} earlier check{{ supersededCount === 1 ? ' was' : 's were' }}
              replaced when the parties changed.
            </p>

            <template v-if="check">
              <p class="hint">
                Run by {{ check.runBy }} on {{ check.runAt.slice(0, 16).replace('T', ' ') }}.
                {{ check.matchCount }} possible match{{ check.matchCount === 1 ? '' : 'es' }}.
              </p>

              <p v-if="!check.matches.length">
                Nothing in the firm's records looks like these parties. A lawyer still decides,
                because the search is only as good as the records.
              </p>
              <div v-for="group in matchesByParty(check)" :key="group.party" class="match-group">
                <h4>{{ group.party }}</h4>
                <ul>
                  <li v-for="match in group.matches" :key="match.id">
                    <Tag :value="labelOfReason(match.reason)" severity="warn" />
                    <RouterLink
                      v-if="match.contactId"
                      :to="{ name: 'contact', params: { id: match.contactId } }"
                    >
                      {{ match.matchedName }}
                    </RouterLink>
                    <RouterLink
                      v-else-if="match.enquiryId"
                      :to="{ name: 'enquiry', params: { id: match.enquiryId } }"
                    >
                      {{ match.matchedName }}
                    </RouterLink>
                    <span v-else>{{ match.matchedName }}</span>
                    <span v-if="match.clientNumber" class="hint">
                      client {{ match.clientNumber }} ({{ match.clientStatus }})
                    </span>
                    <span v-if="match.detail" class="hint">{{ match.detail }}</span>
                    <template v-if="linkable(match)">
                      <template v-if="isLinked(match)">
                        <Tag
                          :value="
                            enquiry.status === 'converted'
                              ? 'Used this record'
                              : 'Will use this record'
                          "
                          severity="success"
                          icon="pi pi-link"
                        />
                        <Button
                          v-if="editable"
                          label="Not them"
                          size="small"
                          text
                          :disabled="working"
                          @click="link(match, null)"
                        />
                      </template>
                      <Button
                        v-else-if="editable"
                        :label="
                          linkable(match)?.kind === 'organisation'
                            ? 'Same organisation'
                            : 'Same person'
                        "
                        icon="pi pi-link"
                        size="small"
                        severity="secondary"
                        outlined
                        :disabled="working"
                        @click="link(match, match.contactId || null)"
                      />
                    </template>
                  </li>
                </ul>
              </div>

              <h4>Decision</h4>
              <ul v-if="check.decisions.length" class="history">
                <li v-for="(d, index) in check.decisions" :key="d.id" :class="{ old: index > 0 }">
                  <strong>{{ labelOf(d.outcome) }}</strong>, by {{ d.decidedBy }} on
                  {{ d.decidedAt.slice(0, 10) }}: {{ d.reasons }}
                </li>
              </ul>
              <p v-else class="hint">Not yet decided.</p>

              <form
                v-if="canDecide && enquiry.status === 'open'"
                class="grid"
                @submit.prevent="decide"
              >
                <label>
                  Outcome
                  <Select
                    v-model="decision.outcome"
                    :options="outcomeOptions"
                    option-label="label"
                    option-value="value"
                  />
                </label>
                <label class="wide">
                  Reasons
                  <Textarea v-model="decision.reasons" rows="2" auto-resize />
                </label>
                <div class="wide">
                  <Button
                    type="submit"
                    label="Record decision"
                    severity="secondary"
                    :loading="working"
                  />
                </div>
              </form>

              <template v-if="check.decisions[0]?.outcome === 'act_with_consent'">
                <h4>Consents</h4>
                <ul v-if="check.consents.length" class="history">
                  <li v-for="c in check.consents" :key="c.id">
                    {{ c.givenBy }}, {{ labelOf(c.method).toLowerCase() }}, {{ c.givenOn }}
                    <span v-if="c.reference" class="hint">({{ c.reference }})</span>
                  </li>
                </ul>
                <p v-else class="hint">No consent recorded yet.</p>
                <form
                  v-if="canManage && enquiry.status === 'open'"
                  class="grid"
                  @submit.prevent="addConsent"
                >
                  <label>
                    Given by
                    <InputText v-model="consent.givenBy" />
                  </label>
                  <label>
                    On
                    <InputText v-model="consent.givenOn" type="date" />
                  </label>
                  <label>
                    How
                    <Select
                      v-model="consent.consentMethod"
                      :options="consentOptions"
                      option-label="label"
                      option-value="value"
                    />
                  </label>
                  <label>
                    Reference
                    <InputText
                      v-model="consent.reference"
                      placeholder="e.g. letter of 1 December"
                    />
                  </label>
                  <div class="wide">
                    <Button
                      type="submit"
                      label="Record consent"
                      severity="secondary"
                      :loading="working"
                    />
                  </div>
                </form>
              </template>
            </template>

            <Message v-if="checkError" severity="error">{{ checkError }}</Message>
            <Button
              v-if="canManage && enquiry.status === 'open'"
              :label="check ? 'Run the check again' : 'Run conflict check'"
              icon="pi pi-search"
              :severity="check ? 'secondary' : undefined"
              :loading="working"
              @click="runCheck"
            />
          </template>
        </Card>
      </div>

      <aside v-if="enquiry" class="side">
        <Card v-if="canManage && ['open', 'accepted'].includes(enquiry.status)">
          <template #title>Next</template>
          <template #content>
            <Message v-if="unanswered.length" severity="warn" :closable="false" class="open-matter">
              {{ unanswered.map(nameOfParty).join(', ') }} may already be in your records. If it is
              the same person or organisation, say so beside the match in the conflict check, or a
              second record is made.
            </Message>
            <div class="actions">
              <Button
                v-if="enquiry.status === 'open'"
                label="Accept"
                icon="pi pi-check"
                :disabled="!enquiry.clearance.cleared"
                :loading="working"
                @click="act('accept')"
              />
              <Button
                v-if="enquiry.status === 'accepted'"
                label="Convert to clients"
                icon="pi pi-user-plus"
                :loading="working"
                @click="act('convert')"
              />
              <Button
                v-if="enquiry.status === 'accepted' && canOpenMatter"
                label="Open matter"
                icon="pi pi-folder-open"
                severity="success"
                @click="openMatter"
              />
              <InputText
                v-model="outcomeReason"
                placeholder="Reason (needed to decline)"
                aria-label="Reason"
              />
              <div class="row">
                <Button
                  label="Decline"
                  severity="danger"
                  outlined
                  :loading="working"
                  @click="act('decline')"
                />
                <Button
                  label="Withdrawn"
                  severity="secondary"
                  outlined
                  :loading="working"
                  @click="act('withdraw')"
                />
              </div>
            </div>
            <Message v-if="actionError" severity="error">{{ actionError }}</Message>
          </template>
        </Card>

        <Card v-if="enquiry.outcomeReason">
          <template #title>Outcome</template>
          <template #content>{{ enquiry.outcomeReason }}</template>
        </Card>

        <Card>
          <template #title>Consultations</template>
          <template #content>
            <ul class="history">
              <li v-for="c in enquiry.consultations" :key="c.id">
                <strong>{{ c.heldAt.slice(0, 16).replace('T', ' ') }}</strong>
                <span v-if="c.durationMinutes !== ''" class="hint"
                  >, {{ c.durationMinutes }} min</span
                >
                <div v-if="c.notes">{{ c.notes }}</div>
                <Button
                  v-if="canManage"
                  icon="pi pi-times"
                  text
                  size="small"
                  severity="danger"
                  aria-label="Remove consultation"
                  @click="removeMeeting(c.id)"
                />
              </li>
              <li v-if="!enquiry.consultations.length" class="hint">None yet.</li>
            </ul>
            <form v-if="canManage" class="stack" @submit.prevent="addMeeting">
              <InputText v-model="meeting.heldAt" type="datetime-local" aria-label="Held at" />
              <InputNumber
                v-model="meeting.durationMinutes"
                placeholder="Minutes"
                :min="0"
                :max="9999"
              />
              <Textarea v-model="meeting.notes" rows="2" auto-resize placeholder="Notes" />
              <Message v-if="meetingError" severity="error">{{ meetingError }}</Message>
              <Button type="submit" label="Add consultation" severity="secondary" />
            </form>
          </template>
        </Card>

        <Card v-if="enquiry.status === 'converted'">
          <template #title>Clients</template>
          <template #content>
            <Button
              v-if="canOpenMatter"
              label="Open matter"
              icon="pi pi-folder-open"
              size="small"
              class="open-matter"
              @click="openMatter"
            />
            <ul class="history">
              <li v-for="p in enquiry.parties.filter((x) => x.clientId)" :key="p.id">
                <RouterLink :to="{ name: 'contact', params: { id: p.contactId } }">{{
                  nameOfParty(p)
                }}</RouterLink>
              </li>
            </ul>
          </template>
        </Card>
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
/* Below the form, the side cards sit side by side. */
.side {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(22rem, 1fr));
  gap: 1rem;
  align-items: start;
}
.grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(14rem, 1fr));
  gap: 0.75rem;
  margin-bottom: 1rem;
}
.grid label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.wide {
  grid-column: 1 / -1;
}
h3,
h4 {
  margin: 0.5rem 0 0;
}
.party {
  display: grid;
  grid-template-columns: 11rem 9rem repeat(4, minmax(7rem, 1fr)) 2.5rem;
  gap: 0.5rem;
  align-items: center;
}
.hint {
  color: var(--p-text-muted-color);
}
.error {
  color: var(--p-red-500);
}
.match-group ul,
.history {
  list-style: none;
  padding: 0;
  margin: 0.25rem 0 0.75rem;
  display: flex;
  flex-direction: column;
  gap: 0.4rem;
}
.match-group li {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  align-items: center;
}
.history .old {
  color: var(--p-text-muted-color);
}
.actions,
.stack {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
.row {
  display: flex;
  gap: 0.5rem;
}
.client-link {
  font-size: 0.875rem;
}
@media (max-width: 960px) {
  .layout,
  .party {
    grid-template-columns: 1fr;
  }
}
.open-matter {
  margin-bottom: 0.75rem;
}
</style>
