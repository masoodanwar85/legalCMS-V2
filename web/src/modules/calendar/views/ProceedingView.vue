<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { RouterLink, useRouter } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import Dialog from 'primevue/dialog'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import AutoComplete, { type AutoCompleteCompleteEvent } from 'primevue/autocomplete'
import Checkbox from 'primevue/checkbox'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useConfirm } from 'primevue/useconfirm'
import { useToast } from 'primevue/usetoast'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import { listStaff, type StaffMember } from '@/modules/admin/api'
import { listContacts, type ContactSummary } from '@/modules/clients/api'
import {
  DEFAULT_ZONE,
  FILED_BY,
  FILING_METHODS,
  FILING_STATUSES,
  HEARING_KINDS,
  OBLIGED_PARTIES,
  ORDER_KINDS,
  PARTY_ROLES,
  PROCEEDING_STATUSES,
  SERVICE_METHODS,
  ZONE_OPTIONS,
  addParty,
  adjournHearing,
  appearingOptions,
  canVerifyObligation,
  createFiling,
  createHearing,
  createObligation,
  createOrder,
  createService,
  deadlineBadge,
  deleteFiling,
  deleteObligation,
  deleteOrder,
  deleteService,
  getProceeding,
  labelOf,
  removeParty,
  scheduleObligation,
  severityOfHearing,
  unlinkMatter,
  updateFiling,
  updateHearing,
  updateProceeding,
  vacateHearing,
  verifyObligation,
  whenOf,
  type CourtOrder,
  type Filing,
  type FilingStatus,
  type Hearing,
  type HearingKind,
  type Obligation,
  type ObligedParty,
  type OrderKind,
  type PartyRole,
  type Proceeding,
  type ProceedingStatus,
  type ServiceMethod,
} from '../api'

/**
 * One court proceeding: its parties, every listing (an adjournment adds a
 * new listing and keeps the old one), the orders made and what they oblige,
 * what was filed and what was served.
 */
const props = defineProps<{ id: string }>()

const auth = useAuthStore()
const router = useRouter()
const confirm = useConfirm()
const toast = useToast()

const proceeding = ref<Proceeding | null>(null)
const loading = ref(false)
const failure = ref<string | null>(null)
const actionError = ref<string | null>(null)
const busy = ref(false)

const canManage = computed(() => auth.can('proceedings.manage'))
const userId = computed(() => auth.user?.id ?? 0)

const options = <T extends string>(values: T[]) =>
  values.map((v) => ({ label: labelOf(v), value: v }))
const statusOptions = options(PROCEEDING_STATUSES)
const roleOptions = options(PARTY_ROLES)
const hearingKindOptions = options(HEARING_KINDS)
const orderKindOptions = options(ORDER_KINDS)
const obligedOptions = options(OBLIGED_PARTIES)
const filedByOptions = options(FILED_BY)
const filingMethodOptions = options(FILING_METHODS)
const filingStatusOptions = options(FILING_STATUSES)
const serviceMethodOptions = options(SERVICE_METHODS)

// ---- loading ------------------------------------------------------------------------

const form = reactive({
  title: '',
  courtName: '',
  registry: '',
  division: '',
  fileNumber: '',
  status: 'active' as ProceedingStatus,
  commencedOn: '',
  concludedOn: '',
  notes: '',
})
const errors = ref<Record<string, string>>({})

function show(found: Proceeding) {
  proceeding.value = found
  Object.assign(form, {
    title: found.title,
    courtName: found.courtName,
    registry: found.registry,
    division: found.division,
    fileNumber: found.fileNumber,
    status: found.status,
    commencedOn: found.commencedOn,
    concludedOn: found.concludedOn,
    notes: found.notes,
  })
  errors.value = {}
}

async function load() {
  loading.value = true
  failure.value = null
  try {
    show(await getProceeding(Number(props.id)))
  } catch (e) {
    failure.value = messageOf(e)
    proceeding.value = null
  } finally {
    loading.value = false
  }
}

async function reload() {
  if (proceeding.value) show(await getProceeding(proceeding.value.id))
}

watch(() => props.id, load, { immediate: true })

async function run(work: () => Promise<unknown>): Promise<boolean> {
  busy.value = true
  actionError.value = null
  try {
    await work()
    await reload()
    return true
  } catch (e) {
    actionError.value = isStale(e)
      ? 'Someone else changed this. Reload the page to see their changes.'
      : messageOf(e)
    return false
  } finally {
    busy.value = false
  }
}

function confirmRemove(what: string, work: () => Promise<unknown>) {
  confirm.require({
    header: 'Remove',
    message: `Remove ${what}?`,
    icon: 'pi pi-exclamation-triangle',
    rejectProps: { label: 'Keep it', severity: 'secondary', text: true },
    acceptProps: { label: 'Remove', severity: 'danger' },
    accept: () => run(work),
  })
}

async function save() {
  if (!proceeding.value) return
  busy.value = true
  errors.value = {}
  try {
    await updateProceeding(proceeding.value.id, { ...form, version: proceeding.value.version })
    await reload()
    toast.add({ severity: 'success', summary: 'Proceeding saved', life: 2500 })
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    actionError.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

// ---- parties ------------------------------------------------------------------------

const contactMatches = ref<ContactSummary[]>([])
async function findContacts(event: AutoCompleteCompleteEvent) {
  try {
    contactMatches.value = (await listContacts({ q: event.query, status: 'active' }, 1, 10)).items
  } catch {
    contactMatches.value = []
  }
}

const party = reactive({
  contact: null as ContactSummary | null,
  role: 'plaintiff' as PartyRole,
  representedBy: null as ContactSummary | null,
  isOurClient: false,
})

const addOneParty = () =>
  run(async () => {
    if (!proceeding.value || !party.contact) return
    await addParty({
      proceedingId: proceeding.value.id,
      contactId: party.contact.id,
      role: party.role,
      isOurClient: party.isOurClient,
      ...(party.representedBy ? { representedById: party.representedBy.id } : {}),
    })
    Object.assign(party, { contact: null, representedBy: null, isOurClient: false })
  })

// ---- hearings -----------------------------------------------------------------------

const hearings = computed(() =>
  [...(proceeding.value?.hearings ?? [])].sort(
    (a, b) => a.listedOn.localeCompare(b.listedOn) || a.id - b.id,
  ),
)
const hearingLabel = (id: number | '' | undefined) => {
  const found = hearings.value.find((h) => h.id === id)
  return found ? whenOf(found.listedOn, found.listedTime, found.timezone) : ''
}

const listing = reactive({
  kind: 'directions' as HearingKind,
  listedOn: '',
  listedTime: '',
  timezone: DEFAULT_ZONE,
  location: '',
  judicialOfficer: '',
  appearingStaffId: null as number | null,
})
const listingErrors = ref<Record<string, string>>({})

async function addListing() {
  if (!proceeding.value) return
  listingErrors.value = {}
  try {
    await createHearing({
      ...listing,
      appearingStaffId: listing.appearingStaffId ?? 0,
      proceedingId: proceeding.value.id,
    })
    Object.assign(listing, {
      listedOn: '',
      listedTime: '',
      location: '',
      judicialOfficer: '',
      appearingStaffId: null,
    })
    await reload()
  } catch (e) {
    listingErrors.value = fieldErrorsOf(e)
    if (!Object.keys(listingErrors.value).length) actionError.value = messageOf(e)
  }
}

const staff = ref<StaffMember[]>([])

async function loadStaff() {
  if (!canManage.value || !auth.can('staff.view')) return
  try {
    staff.value = (await listStaff(1, 100)).items.filter((s) => s.status === 'active')
  } catch {
    // The rest of the page works without the list; nobody can be chosen.
    staff.value = []
  }
}
loadStaff()

const setAppearing = (hearing: Hearing, staffId: number | null) =>
  run(() => updateHearing(hearing.id, { appearingStaffId: staffId ?? 0, version: hearing.version }))

const adjourning = ref<Hearing | null>(null)
const adjourn = reactive({ listedOn: '', listedTime: '', timezone: DEFAULT_ZONE, reason: '' })
const adjournErrors = ref<Record<string, string>>({})

function startAdjourn(hearing: Hearing) {
  adjourning.value = hearing
  Object.assign(adjourn, {
    listedOn: '',
    listedTime: hearing.listedTime,
    timezone: hearing.timezone,
    reason: '',
  })
  adjournErrors.value = {}
}

async function saveAdjourn() {
  const hearing = adjourning.value
  if (!hearing) return
  adjournErrors.value = {}
  try {
    await adjournHearing(hearing.id, { ...adjourn }, hearing.version)
    adjourning.value = null
    await reload()
  } catch (e) {
    adjournErrors.value = fieldErrorsOf(e)
    if (!Object.keys(adjournErrors.value).length) adjournErrors.value = { reason: messageOf(e) }
  }
}

const vacatingHearing = ref<Hearing | null>(null)
const vacateReason = ref('')
async function saveVacate() {
  const hearing = vacatingHearing.value
  if (!hearing) return
  if (await run(() => vacateHearing(hearing.id, vacateReason.value, hearing.version))) {
    vacatingHearing.value = null
    vacateReason.value = ''
  }
}

const outcomeOf = reactive<Record<number, string>>({})
const markHeard = (hearing: Hearing) =>
  run(() =>
    updateHearing(hearing.id, {
      status: 'heard',
      outcome: outcomeOf[hearing.id] ?? hearing.outcome,
      version: hearing.version,
    }),
  )

// ---- orders and obligations ---------------------------------------------------------

const order = reactive({
  madeOn: '',
  kind: 'interlocutory' as OrderKind,
  judicialOfficer: '',
  summary: '',
  sourceReference: '',
  hearingId: null as number | null,
})
const orderErrors = ref<Record<string, string>>({})
const hearingOptions = computed(() =>
  hearings.value.map((h) => ({
    label: `${labelOf(h.kind)} ${whenOf(h.listedOn, h.listedTime, h.timezone)}`,
    value: h.id,
  })),
)

async function addOrder() {
  if (!proceeding.value) return
  orderErrors.value = {}
  try {
    await createOrder({
      proceedingId: proceeding.value.id,
      madeOn: order.madeOn,
      kind: order.kind,
      judicialOfficer: order.judicialOfficer,
      summary: order.summary,
      sourceReference: order.sourceReference,
      ...(order.hearingId ? { hearingId: order.hearingId } : {}),
    })
    Object.assign(order, {
      madeOn: '',
      judicialOfficer: '',
      summary: '',
      sourceReference: '',
      hearingId: null,
    })
    await reload()
  } catch (e) {
    orderErrors.value = fieldErrorsOf(e)
    if (!Object.keys(orderErrors.value).length) actionError.value = messageOf(e)
  }
}

const obligationFor = ref<CourtOrder | null>(null)
const obligation = reactive({
  description: '',
  pageReference: '',
  obligedParty: 'us' as ObligedParty,
  dueOn: '',
  dueTime: '',
  timezone: DEFAULT_ZONE,
})
const obligationErrors = ref<Record<string, string>>({})

function startObligation(found: CourtOrder) {
  obligationFor.value = found
  Object.assign(obligation, {
    description: '',
    pageReference: '',
    obligedParty: 'us',
    dueOn: '',
    dueTime: '',
    timezone: DEFAULT_ZONE,
  })
  obligationErrors.value = {}
}

async function saveObligation() {
  if (!obligationFor.value) return
  obligationErrors.value = {}
  try {
    await createObligation({ ...obligation, courtOrderId: obligationFor.value.id })
    obligationFor.value = null
    await reload()
  } catch (e) {
    obligationErrors.value = fieldErrorsOf(e)
    if (!Object.keys(obligationErrors.value).length)
      obligationErrors.value = { description: messageOf(e) }
  }
}

const scheduling = ref<Obligation | null>(null)
const scheduleMatterId = ref<number | null>(null)
const matterOptions = computed(() =>
  (proceeding.value?.matters ?? []).map((m) => ({
    label: `${m.matterNumber} ${m.title}`,
    value: m.matterId,
  })),
)

function startSchedule(found: Obligation) {
  if (matterOptions.value.length <= 1) {
    run(() => scheduleObligation(found.id, found.version))
    return
  }
  scheduling.value = found
  scheduleMatterId.value = null
}

async function saveSchedule() {
  const found = scheduling.value
  if (!found || !scheduleMatterId.value) return
  if (await run(() => scheduleObligation(found.id, found.version, scheduleMatterId.value ?? 0)))
    scheduling.value = null
}

// ---- filings and service ------------------------------------------------------------

const filing = reactive({
  documentTitle: '',
  filedBy: 'us' as Filing['filedBy'],
  filingMethod: 'online' as Filing['filingMethod'],
  status: 'lodged' as FilingStatus,
  lodgedOn: '',
  courtReference: '',
})
const filingErrors = ref<Record<string, string>>({})

async function addFiling() {
  if (!proceeding.value) return
  filingErrors.value = {}
  try {
    await createFiling({ ...filing, proceedingId: proceeding.value.id })
    Object.assign(filing, { documentTitle: '', lodgedOn: '', courtReference: '' })
    await reload()
  } catch (e) {
    filingErrors.value = fieldErrorsOf(e)
    if (!Object.keys(filingErrors.value).length) actionError.value = messageOf(e)
  }
}

const setFilingStatus = (found: Filing, status: FilingStatus) =>
  run(() => updateFiling(found.id, { status, version: found.version }))

const service = reactive({
  documentTitle: '',
  servedOn: '',
  servedTime: '',
  serviceMethod: 'email' as ServiceMethod,
  contact: null as ContactSummary | null,
  servedOnName: '',
  servedBy: '',
  filingId: null as number | null,
})
const serviceErrors = ref<Record<string, string>>({})
const filingOptions = computed(() =>
  (proceeding.value?.filings ?? []).map((f) => ({ label: f.documentTitle, value: f.id })),
)

async function addService() {
  if (!proceeding.value) return
  serviceErrors.value = {}
  try {
    await createService({
      proceedingId: proceeding.value.id,
      documentTitle: service.documentTitle,
      servedOn: service.servedOn,
      servedTime: service.servedTime,
      serviceMethod: service.serviceMethod,
      servedBy: service.servedBy,
      ...(service.contact
        ? { servedOnId: service.contact.id }
        : { servedOnName: service.servedOnName }),
      ...(service.filingId ? { filingId: service.filingId } : {}),
    })
    Object.assign(service, {
      documentTitle: '',
      servedOn: '',
      servedTime: '',
      contact: null,
      servedOnName: '',
      filingId: null,
    })
    await reload()
  } catch (e) {
    serviceErrors.value = fieldErrorsOf(e)
    if (!Object.keys(serviceErrors.value).length) actionError.value = messageOf(e)
  }
}

const openDeadline = (id: number | '') => id && router.push({ name: 'deadline', params: { id } })
</script>

<template>
  <div class="page">
    <Message v-if="failure" severity="error">{{ failure }}</Message>
    <p v-else-if="loading && !proceeding" class="hint">Loading…</p>

    <template v-if="proceeding">
      <div class="head">
        <div>
          <h1>{{ proceeding.title }}</h1>
          <p class="hint">
            {{
              [proceeding.courtName, proceeding.registry, proceeding.fileNumber]
                .filter(Boolean)
                .join(' · ')
            }}
          </p>
        </div>
        <Tag
          :value="labelOf(proceeding.status)"
          :severity="proceeding.status === 'active' ? 'info' : 'secondary'"
        />
      </div>

      <Message v-if="actionError" severity="error" @close="actionError = null">{{
        actionError
      }}</Message>

      <div class="columns">
        <Card>
          <template #title>Details</template>
          <template #content>
            <form class="grid" @submit.prevent="save">
              <label class="wide">
                Title
                <InputText v-model="form.title" :invalid="!!errors.title" :disabled="!canManage" />
                <small v-if="errors.title" class="error">{{ errors.title }}</small>
              </label>
              <label class="wide">
                Court
                <InputText
                  v-model="form.courtName"
                  :invalid="!!errors.courtName"
                  :disabled="!canManage"
                />
                <small v-if="errors.courtName" class="error">{{ errors.courtName }}</small>
              </label>
              <label>
                Registry
                <InputText v-model="form.registry" :disabled="!canManage" />
              </label>
              <label>
                Division or list
                <InputText v-model="form.division" :disabled="!canManage" />
              </label>
              <label>
                File number
                <InputText
                  v-model="form.fileNumber"
                  :invalid="!!errors.fileNumber"
                  :disabled="!canManage"
                />
                <small v-if="errors.fileNumber" class="error">{{ errors.fileNumber }}</small>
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
              <label>
                Commenced
                <InputText v-model="form.commencedOn" type="date" :disabled="!canManage" />
              </label>
              <label>
                Concluded
                <InputText
                  v-model="form.concludedOn"
                  type="date"
                  :invalid="!!errors.concludedOn"
                  :disabled="!canManage"
                />
                <small v-if="errors.concludedOn" class="error">{{ errors.concludedOn }}</small>
              </label>
              <label class="wide">
                Notes
                <Textarea v-model="form.notes" rows="2" auto-resize :disabled="!canManage" />
              </label>
              <div v-if="canManage" class="wide">
                <Button type="submit" label="Save" :loading="busy" />
              </div>
            </form>
          </template>
        </Card>

        <div class="stack">
          <Card>
            <template #title>Matters</template>
            <template #content>
              <ul class="list">
                <li v-for="m in proceeding.matters" :key="m.id">
                  <RouterLink :to="{ name: 'matter', params: { id: m.matterId } }" class="grow">
                    {{ m.matterNumber }} {{ m.title }}
                  </RouterLink>
                  <Button
                    v-if="canManage && proceeding.matters.length > 1"
                    icon="pi pi-times"
                    text
                    size="small"
                    severity="secondary"
                    aria-label="Unlink matter"
                    @click="
                      confirmRemove(`the link to ${m.matterNumber}`, () => unlinkMatter(m.id))
                    "
                  />
                </li>
              </ul>
              <p class="hint small">Link another matter from that matter's page.</p>
            </template>
          </Card>

          <Card>
            <template #title>Parties</template>
            <template #content>
              <ul class="list">
                <li v-for="p in proceeding.participants ?? []" :key="p.id">
                  <span class="grow">
                    <strong>{{ p.name }}</strong>
                    <span class="hint small">
                      {{ labelOf(p.role)
                      }}<template v-if="p.representedBy">
                        · represented by {{ p.representedBy }}</template
                      >
                    </span>
                  </span>
                  <Tag v-if="p.isOurClient" value="Our client" severity="info" />
                  <Button
                    v-if="canManage"
                    icon="pi pi-times"
                    text
                    size="small"
                    severity="secondary"
                    aria-label="Remove party"
                    @click="confirmRemove(p.name, () => removeParty(p.id))"
                  />
                </li>
                <li v-if="!(proceeding.participants ?? []).length" class="hint">No parties yet.</li>
              </ul>
              <form v-if="canManage" class="row" @submit.prevent="addOneParty">
                <AutoComplete
                  v-model="party.contact"
                  :suggestions="contactMatches"
                  option-label="displayName"
                  placeholder="Find a contact"
                  aria-label="Party"
                  @complete="findContacts"
                />
                <Select
                  v-model="party.role"
                  :options="roleOptions"
                  option-label="label"
                  option-value="value"
                  aria-label="Role"
                />
                <AutoComplete
                  v-model="party.representedBy"
                  :suggestions="contactMatches"
                  option-label="displayName"
                  placeholder="Represented by (optional)"
                  aria-label="Represented by"
                  @complete="findContacts"
                />
                <label class="check">
                  <Checkbox v-model="party.isOurClient" binary />
                  <span>Our client</span>
                </label>
                <Button
                  type="submit"
                  label="Add"
                  size="small"
                  severity="secondary"
                  :disabled="!party.contact || busy"
                />
              </form>
            </template>
          </Card>
        </div>
      </div>

      <Card>
        <template #title>Listings</template>
        <template #content>
          <p class="hint small">
            An adjournment keeps the old listing and adds the new date. Deadlines are never moved by
            it: change those one by one, with their own source.
          </p>
          <ul class="list">
            <li v-for="h in hearings" :key="h.id" :class="{ past: h.status !== 'listed' }">
              <span class="grow">
                <strong>{{ labelOf(h.kind) }}</strong>
                {{ whenOf(h.listedOn, h.listedTime, h.timezone) }}
                <span class="hint small">
                  {{
                    [h.location, h.judicialOfficer, h.appearingName && `${h.appearingName} going`]
                      .filter(Boolean)
                      .join(' · ')
                  }}
                </span>
                <span v-if="h.adjournedFromHearingId" class="hint small">
                  Adjourned from {{ hearingLabel(h.adjournedFromHearingId) }}
                </span>
                <span v-if="h.status === 'adjourned'" class="hint small">
                  Adjourned<template v-if="h.adjournedToId">
                    to {{ hearingLabel(h.adjournedToId) }}</template
                  >: {{ h.adjournmentReason }}
                </span>
                <span v-if="h.status === 'vacated'" class="hint small"
                  >Vacated: {{ h.adjournmentReason }}</span
                >
                <span v-if="h.outcome" class="small">Outcome: {{ h.outcome }}</span>
                <span v-if="canManage && h.status === 'listed'" class="row">
                  <Select
                    v-if="staff.length"
                    :model-value="h.appearingStaffId || null"
                    :options="appearingOptions(staff, h)"
                    option-label="label"
                    option-value="value"
                    placeholder="Who is going"
                    aria-label="Who is going"
                    size="small"
                    show-clear
                    :disabled="busy"
                    @update:model-value="setAppearing(h, $event)"
                  />
                  <InputText
                    v-model="outcomeOf[h.id]"
                    placeholder="Outcome"
                    aria-label="Outcome"
                    size="small"
                  />
                  <Button label="Heard" size="small" text @click="markHeard(h)" />
                  <Button label="Adjourn" size="small" text @click="startAdjourn(h)" />
                  <Button
                    label="Vacate"
                    size="small"
                    text
                    severity="danger"
                    @click="vacatingHearing = h"
                  />
                </span>
              </span>
              <Tag :value="labelOf(h.status)" :severity="severityOfHearing[h.status]" />
            </li>
            <li v-if="!hearings.length" class="hint">No listings yet.</li>
          </ul>
          <form v-if="canManage" class="row" @submit.prevent="addListing">
            <Select
              v-model="listing.kind"
              :options="hearingKindOptions"
              option-label="label"
              option-value="value"
              aria-label="Kind"
            />
            <InputText
              v-model="listing.listedOn"
              type="date"
              aria-label="Date"
              :invalid="!!listingErrors.listedOn"
            />
            <InputText
              v-model="listing.listedTime"
              type="time"
              aria-label="Time"
              :invalid="!!listingErrors.listedTime"
            />
            <Select
              v-model="listing.timezone"
              :options="ZONE_OPTIONS"
              option-label="label"
              option-value="value"
              aria-label="Time zone"
            />
            <InputText v-model="listing.location" placeholder="Courtroom" aria-label="Location" />
            <InputText
              v-model="listing.judicialOfficer"
              placeholder="Before"
              aria-label="Judicial officer"
            />
            <Select
              v-if="staff.length"
              v-model="listing.appearingStaffId"
              :options="appearingOptions(staff)"
              option-label="label"
              option-value="value"
              placeholder="Who is going"
              aria-label="Who is going to the new listing"
              show-clear
            />
            <Button
              type="submit"
              label="Add listing"
              size="small"
              severity="secondary"
              :disabled="!listing.listedOn"
            />
          </form>
          <small v-for="(m, k) in listingErrors" :key="k" class="error">{{ m }}</small>
        </template>
      </Card>

      <Card>
        <template #title>Orders</template>
        <template #content>
          <div v-for="o in proceeding.orders ?? []" :key="o.id" class="order">
            <div class="row">
              <span class="grow">
                <strong>{{ o.madeOn }}</strong> {{ labelOf(o.kind) }} · {{ o.summary }}
                <span class="hint small">{{
                  [o.judicialOfficer, o.sourceReference].filter(Boolean).join(' · ')
                }}</span>
              </span>
              <Button
                v-if="canManage"
                label="Add obligation"
                size="small"
                text
                @click="startObligation(o)"
              />
              <Button
                v-if="canManage"
                icon="pi pi-trash"
                text
                size="small"
                severity="secondary"
                aria-label="Delete order"
                @click="confirmRemove('this order and its obligations', () => deleteOrder(o.id))"
              />
            </div>
            <ul class="list obligations">
              <li v-for="ob in o.obligations" :key="ob.id">
                <span class="grow">
                  {{ ob.description }}
                  <span class="hint small">
                    {{ labelOf(ob.obligedParty) }} · {{ ob.pageReference }}
                    <template v-if="ob.dueOn">
                      · due {{ whenOf(ob.dueOn, ob.dueTime, ob.timezone) }}</template
                    >
                  </span>
                </span>
                <Tag
                  v-if="ob.deadlineId"
                  value="Deadline set"
                  severity="success"
                  class="link"
                  @click="openDeadline(ob.deadlineId)"
                />
                <Tag
                  v-else-if="ob.verifiedAt"
                  :value="`Verified by ${ob.verifiedBy}`"
                  severity="success"
                />
                <Tag v-else value="Not verified" severity="warn" />
                <Button
                  v-if="canVerifyObligation(ob, userId, auth.can)"
                  label="Verify"
                  size="small"
                  text
                  @click="run(() => verifyObligation(ob.id, ob.version))"
                />
                <Button
                  v-if="auth.can('calendar.manage') && ob.verifiedAt && !ob.deadlineId && ob.dueOn"
                  label="Make deadline"
                  size="small"
                  text
                  @click="startSchedule(ob)"
                />
                <Button
                  v-if="canManage && !ob.deadlineId"
                  icon="pi pi-times"
                  text
                  size="small"
                  severity="secondary"
                  aria-label="Remove obligation"
                  @click="confirmRemove('this obligation', () => deleteObligation(ob.id))"
                />
              </li>
            </ul>
          </div>
          <p v-if="!(proceeding.orders ?? []).length" class="hint">No orders recorded.</p>

          <form v-if="canManage" class="row" @submit.prevent="addOrder">
            <InputText
              v-model="order.madeOn"
              type="date"
              aria-label="Made on"
              :invalid="!!orderErrors.madeOn"
            />
            <Select
              v-model="order.kind"
              :options="orderKindOptions"
              option-label="label"
              option-value="value"
              aria-label="Kind"
            />
            <InputText
              v-model="order.summary"
              placeholder="Summary"
              aria-label="Summary"
              :invalid="!!orderErrors.summary"
            />
            <InputText
              v-model="order.judicialOfficer"
              placeholder="Made by"
              aria-label="Judicial officer"
            />
            <InputText
              v-model="order.sourceReference"
              placeholder="Sealed order ref"
              aria-label="Source reference"
            />
            <Select
              v-if="hearingOptions.length"
              v-model="order.hearingId"
              :options="hearingOptions"
              option-label="label"
              option-value="value"
              placeholder="At listing"
              show-clear
              aria-label="Listing"
            />
            <Button
              type="submit"
              label="Add order"
              size="small"
              severity="secondary"
              :disabled="!order.madeOn || !order.summary.trim()"
            />
          </form>
          <small v-for="(m, k) in orderErrors" :key="k" class="error">{{ m }}</small>
        </template>
      </Card>

      <div class="columns">
        <Card>
          <template #title>Filed documents</template>
          <template #content>
            <ul class="list">
              <li v-for="f in proceeding.filings ?? []" :key="f.id">
                <span class="grow">
                  {{ f.documentTitle }}
                  <span class="hint small">
                    {{
                      [
                        `by ${labelOf(f.filedBy)}`,
                        labelOf(f.filingMethod),
                        f.lodgedOn && `lodged ${f.lodgedOn}`,
                        f.courtReference,
                      ]
                        .filter(Boolean)
                        .join(' · ')
                    }}
                  </span>
                </span>
                <Select
                  v-if="canManage"
                  :model-value="f.status"
                  :options="filingStatusOptions"
                  option-label="label"
                  option-value="value"
                  size="small"
                  aria-label="Status"
                  @update:model-value="(v: FilingStatus) => setFilingStatus(f, v)"
                />
                <Tag v-else :value="labelOf(f.status)" />
                <Button
                  v-if="canManage"
                  icon="pi pi-times"
                  text
                  size="small"
                  severity="secondary"
                  aria-label="Remove filing"
                  @click="confirmRemove(f.documentTitle, () => deleteFiling(f.id))"
                />
              </li>
              <li v-if="!(proceeding.filings ?? []).length" class="hint">Nothing filed yet.</li>
            </ul>
            <form v-if="canManage" class="row" @submit.prevent="addFiling">
              <InputText
                v-model="filing.documentTitle"
                placeholder="Document"
                aria-label="Document"
                :invalid="!!filingErrors.documentTitle"
              />
              <Select
                v-model="filing.filedBy"
                :options="filedByOptions"
                option-label="label"
                option-value="value"
                aria-label="Filed by"
              />
              <Select
                v-model="filing.filingMethod"
                :options="filingMethodOptions"
                option-label="label"
                option-value="value"
                aria-label="Method"
              />
              <Select
                v-model="filing.status"
                :options="filingStatusOptions"
                option-label="label"
                option-value="value"
                aria-label="Status"
              />
              <InputText
                v-model="filing.lodgedOn"
                type="date"
                aria-label="Lodged on"
                :invalid="!!filingErrors.lodgedOn"
              />
              <InputText
                v-model="filing.courtReference"
                placeholder="Court reference"
                aria-label="Court reference"
              />
              <Button
                type="submit"
                label="Add"
                size="small"
                severity="secondary"
                :disabled="!filing.documentTitle.trim()"
              />
            </form>
            <small v-for="(m, k) in filingErrors" :key="k" class="error">{{ m }}</small>
          </template>
        </Card>

        <Card>
          <template #title>Service</template>
          <template #content>
            <ul class="list">
              <li v-for="s in proceeding.services ?? []" :key="s.id">
                <span class="grow">
                  {{ s.documentTitle }} on {{ s.servedOnName }}
                  <span class="hint small">
                    {{
                      [
                        labelOf(s.serviceMethod),
                        whenOf(s.servedOn, s.servedTime, ''),
                        s.servedBy && `by ${s.servedBy}`,
                      ]
                        .filter(Boolean)
                        .join(' · ')
                    }}
                  </span>
                </span>
                <Button
                  v-if="canManage"
                  icon="pi pi-times"
                  text
                  size="small"
                  severity="secondary"
                  aria-label="Remove service"
                  @click="confirmRemove('this record of service', () => deleteService(s.id))"
                />
              </li>
              <li v-if="!(proceeding.services ?? []).length" class="hint">No service recorded.</li>
            </ul>
            <form v-if="canManage" class="row" @submit.prevent="addService">
              <InputText
                v-model="service.documentTitle"
                placeholder="Document"
                aria-label="Document"
                :invalid="!!serviceErrors.documentTitle"
              />
              <Select
                v-if="filingOptions.length"
                v-model="service.filingId"
                :options="filingOptions"
                option-label="label"
                option-value="value"
                placeholder="Filed document"
                show-clear
                aria-label="Filed document"
              />
              <AutoComplete
                v-model="service.contact"
                :suggestions="contactMatches"
                option-label="displayName"
                placeholder="Served on (contact)"
                aria-label="Served on"
                @complete="findContacts"
              />
              <InputText
                v-if="!service.contact"
                v-model="service.servedOnName"
                placeholder="or name"
                aria-label="Served on name"
                :invalid="!!serviceErrors.servedOnName"
              />
              <Select
                v-model="service.serviceMethod"
                :options="serviceMethodOptions"
                option-label="label"
                option-value="value"
                aria-label="Method"
              />
              <InputText
                v-model="service.servedOn"
                type="date"
                aria-label="Served on date"
                :invalid="!!serviceErrors.servedOn"
              />
              <InputText v-model="service.servedTime" type="time" aria-label="Time" />
              <InputText
                v-model="service.servedBy"
                placeholder="Served by"
                aria-label="Served by"
              />
              <Button
                type="submit"
                label="Add"
                size="small"
                severity="secondary"
                :disabled="!service.documentTitle.trim() || !service.servedOn"
              />
            </form>
            <small v-for="(m, k) in serviceErrors" :key="k" class="error">{{ m }}</small>
          </template>
        </Card>
      </div>

      <Card>
        <template #title>Deadlines</template>
        <template #content>
          <ul class="list">
            <li
              v-for="d in proceeding.deadlines ?? []"
              :key="d.id"
              class="link"
              @click="openDeadline(d.id)"
            >
              <span class="grow">
                {{ d.title }}
                <span class="hint small"
                  >{{ whenOf(d.dueOn, d.dueTime, d.timezone) }} · {{ d.sourceReference }}</span
                >
              </span>
              <Tag
                v-if="deadlineBadge(d)"
                :value="deadlineBadge(d)!.label"
                :severity="deadlineBadge(d)!.severity"
              />
              <Tag v-if="d.status === 'open' && !d.verified" value="Not verified" severity="warn" />
            </li>
            <li v-if="!(proceeding.deadlines ?? []).length" class="hint">
              No deadlines linked to this proceeding.
            </li>
          </ul>
        </template>
      </Card>
    </template>

    <Dialog
      :visible="!!adjourning"
      modal
      header="Adjourn listing"
      :style="{ width: 'min(34rem, 95vw)' }"
      @update:visible="adjourning = null"
    >
      <form class="grid" @submit.prevent="saveAdjourn">
        <label>
          New date
          <InputText v-model="adjourn.listedOn" type="date" :invalid="!!adjournErrors.listedOn" />
          <small v-if="adjournErrors.listedOn" class="error">{{ adjournErrors.listedOn }}</small>
        </label>
        <label>
          Time
          <InputText v-model="adjourn.listedTime" type="time" />
        </label>
        <label class="wide">
          Time zone
          <Select
            v-model="adjourn.timezone"
            :options="ZONE_OPTIONS"
            option-label="label"
            option-value="value"
          />
        </label>
        <label class="wide">
          Reason
          <Textarea
            v-model="adjourn.reason"
            rows="2"
            auto-resize
            :invalid="!!adjournErrors.reason"
          />
          <small v-if="adjournErrors.reason" class="error">{{ adjournErrors.reason }}</small>
        </label>
        <p class="wide hint small">
          Deadlines on this proceeding are not moved. Review them separately.
        </p>
        <div class="wide"><Button type="submit" label="Adjourn" /></div>
      </form>
    </Dialog>

    <Dialog
      :visible="!!vacatingHearing"
      modal
      header="Vacate listing"
      :style="{ width: 'min(30rem, 95vw)' }"
      @update:visible="vacatingHearing = null"
    >
      <form class="stack" @submit.prevent="saveVacate">
        <label class="col">
          Reason
          <Textarea v-model="vacateReason" rows="2" auto-resize />
        </label>
        <div>
          <Button type="submit" label="Vacate" severity="danger" :disabled="!vacateReason.trim()" />
        </div>
      </form>
    </Dialog>

    <Dialog
      :visible="!!obligationFor"
      modal
      header="Obligation under this order"
      :style="{ width: 'min(36rem, 95vw)' }"
      @update:visible="obligationFor = null"
    >
      <form class="grid" @submit.prevent="saveObligation">
        <label class="wide">
          What must be done
          <Textarea
            v-model="obligation.description"
            rows="2"
            auto-resize
            :invalid="!!obligationErrors.description"
          />
          <small v-if="obligationErrors.description" class="error">{{
            obligationErrors.description
          }}</small>
        </label>
        <label>
          Where in the order
          <InputText
            v-model="obligation.pageReference"
            placeholder="Order 3, page 2"
            :invalid="!!obligationErrors.pageReference"
          />
          <small v-if="obligationErrors.pageReference" class="error">{{
            obligationErrors.pageReference
          }}</small>
        </label>
        <label>
          By whom
          <Select
            v-model="obligation.obligedParty"
            :options="obligedOptions"
            option-label="label"
            option-value="value"
          />
        </label>
        <label>
          Due
          <InputText v-model="obligation.dueOn" type="date" :invalid="!!obligationErrors.dueOn" />
        </label>
        <label>
          Time
          <InputText
            v-model="obligation.dueTime"
            type="time"
            :invalid="!!obligationErrors.dueTime"
          />
        </label>
        <label class="wide">
          Time zone
          <Select
            v-model="obligation.timezone"
            :options="ZONE_OPTIONS"
            option-label="label"
            option-value="value"
          />
        </label>
        <p class="wide hint small">
          Copy the date exactly as the order states it. A second person verifies it before it
          becomes a deadline.
        </p>
        <div class="wide"><Button type="submit" label="Add obligation" /></div>
      </form>
    </Dialog>

    <Dialog
      :visible="!!scheduling"
      modal
      header="Which matter is the deadline for?"
      :style="{ width: 'min(30rem, 95vw)' }"
      @update:visible="scheduling = null"
    >
      <form class="stack" @submit.prevent="saveSchedule">
        <Select
          v-model="scheduleMatterId"
          :options="matterOptions"
          option-label="label"
          option-value="value"
          placeholder="Matter"
        />
        <div><Button type="submit" label="Make deadline" :disabled="!scheduleMatterId" /></div>
      </form>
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
  margin: 0.25rem 0 0.75rem;
}
.small {
  font-size: 0.875rem;
  margin: 0;
}
.columns {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(24rem, 1fr));
  gap: 1rem;
  margin-bottom: 1rem;
}
.page > :deep(.p-card) {
  margin-bottom: 1rem;
}
.stack {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}
.list {
  list-style: none;
  padding: 0;
  margin: 0 0 0.75rem;
}
.list li {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.4rem 0;
  border-bottom: 1px solid var(--p-content-border-color);
}
.list li.past {
  opacity: 0.75;
}
.grow {
  flex: 1;
  display: flex;
  flex-direction: column;
}
.row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
  margin: 0.5rem 0;
}
.order {
  margin-bottom: 0.75rem;
}
.obligations {
  margin-left: 1.5rem;
}
.check {
  display: flex;
  align-items: center;
  gap: 0.35rem;
}
.link {
  cursor: pointer;
}
.grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.75rem;
}
.grid label,
.col {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.wide {
  grid-column: 1 / -1;
}
.error {
  color: var(--p-red-500);
  display: block;
}
</style>
