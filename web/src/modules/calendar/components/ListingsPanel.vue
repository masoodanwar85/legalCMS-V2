<script setup lang="ts">
import { computed, reactive, ref } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import Dialog from 'primevue/dialog'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { listStaff, type StaffMember } from '@/modules/admin/api'
import { useChanges } from '../useChanges'
import {
  DEFAULT_ZONE,
  HEARING_KINDS,
  ZONE_OPTIONS,
  adjournHearing,
  appearingOptions,
  createHearing,
  labelOf,
  severityOfHearing,
  updateHearing,
  vacateHearing,
  whenOf,
  type Hearing,
  type HearingKind,
  type Proceeding,
} from '../api'

/** Every listing of the case. An adjournment adds a new one and keeps the old. */
const props = defineProps<{ proceeding: Proceeding; reload: () => Promise<void> }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('proceedings.manage'))
const { clear, busy, failure, errors, run } = useChanges(() => props.reload())

const hearings = computed(() =>
  [...(props.proceeding.hearings ?? [])].sort(
    (a, b) => a.listedOn.localeCompare(b.listedOn) || a.id - b.id,
  ),
)
const hearingLabel = (id: number | '' | undefined) => {
  const found = hearings.value.find((h) => h.id === id)
  return found ? whenOf(found.listedOn, found.listedTime, found.timezone) : ''
}

const staff = ref<StaffMember[]>([])
async function loadStaff() {
  if (!canManage.value || !auth.can('staff.view')) return
  try {
    staff.value = (await listStaff(1, 100)).items.filter((s) => s.status === 'active')
  } catch {
    // The rest of the card works without the list; nobody can be chosen.
    staff.value = []
  }
}
loadStaff()

// ---- adding ----------------------------------------------------------------------------

const kindOptions = HEARING_KINDS.map((value) => ({ label: labelOf(value), value }))
const adding = ref(false)
const form = reactive({
  kind: 'directions' as HearingKind,
  listedOn: '',
  listedTime: '',
  timezone: DEFAULT_ZONE,
  location: '',
  judicialOfficer: '',
  appearingStaffId: null as number | null,
})

function start() {
  clear()
  Object.assign(form, {
    kind: 'directions',
    listedOn: '',
    listedTime: '',
    timezone: DEFAULT_ZONE,
    location: '',
    judicialOfficer: '',
    appearingStaffId: null,
  })
  adding.value = true
}
defineExpose({ start })

async function add() {
  const input = {
    ...form,
    appearingStaffId: form.appearingStaffId ?? 0,
    proceedingId: props.proceeding.id,
  }
  if (await run(() => createHearing(input))) adding.value = false
}

/** Whether the list of who is going stands in for the plain name. */
const canChoose = (hearing: Hearing) =>
  canManage.value && hearing.status === 'listed' && staff.value.length > 0

const setAppearing = (hearing: Hearing, staffId: number | null) =>
  run(() => updateHearing(hearing.id, { appearingStaffId: staffId ?? 0, version: hearing.version }))

// ---- heard, adjourned, vacated -----------------------------------------------------------

type Ending = 'hear' | 'adjourn' | 'vacate'
const ending = ref<{ how: Ending; hearing: Hearing } | null>(null)
const words = { hear: 'Heard', adjourn: 'Adjourn', vacate: 'Vacate' }
/** What the dialog holds: `text` is the outcome when heard, and otherwise the reason. */
const end = reactive({ listedOn: '', listedTime: '', timezone: DEFAULT_ZONE, text: '' })

function openDialog(how: Ending, hearing: Hearing) {
  clear()
  Object.assign(end, {
    listedOn: '',
    listedTime: hearing.listedTime,
    timezone: hearing.timezone,
    text: how === 'hear' ? hearing.outcome : '',
  })
  ending.value = { how, hearing }
}
function closeDialog() {
  ending.value = null
  clear()
}

async function saveEnding() {
  if (!ending.value) return
  const { how, hearing } = ending.value
  const work = {
    hear: () =>
      updateHearing(hearing.id, { status: 'heard', outcome: end.text, version: hearing.version }),
    adjourn: () =>
      adjournHearing(
        hearing.id,
        {
          listedOn: end.listedOn,
          listedTime: end.listedTime,
          timezone: end.timezone,
          reason: end.text,
        },
        hearing.version,
      ),
    vacate: () => vacateHearing(hearing.id, end.text, hearing.version),
  }[how]
  if (await run(work)) ending.value = null
}
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Listings</span>
        <div v-if="canManage && !adding" class="actions">
          <Button label="Add listing" size="small" @click="start" />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure && !ending" severity="error" @close="failure = null">{{
        failure
      }}</Message>
      <form v-if="adding" class="grid" @submit.prevent="add">
        <label>
          Kind
          <Select
            v-model="form.kind"
            :options="kindOptions"
            option-label="label"
            option-value="value"
          /> </label
        ><label>
          Date
          <InputText v-model="form.listedOn" type="date" :invalid="!!errors.listedOn" />
          <small v-if="errors.listedOn" class="error">{{ errors.listedOn }}</small> </label
        ><label>
          Time
          <InputText v-model="form.listedTime" type="time" :invalid="!!errors.listedTime" />
          <small v-if="errors.listedTime" class="error">{{ errors.listedTime }}</small> </label
        ><label>
          Time zone
          <Select
            v-model="form.timezone"
            :options="ZONE_OPTIONS"
            option-label="label"
            option-value="value"
          /> </label
        ><label>
          Courtroom
          <InputText v-model="form.location" :invalid="!!errors.location" />
          <small v-if="errors.location" class="error">{{ errors.location }}</small> </label
        ><label>
          Before
          <InputText v-model="form.judicialOfficer" :invalid="!!errors.judicialOfficer" />
          <small v-if="errors.judicialOfficer" class="error">{{ errors.judicialOfficer }}</small>
        </label>
        <label v-if="staff.length">
          Who is going
          <Select
            v-model="form.appearingStaffId"
            :options="appearingOptions(staff)"
            option-label="label"
            option-value="value"
            placeholder="Nobody yet"
            show-clear
            :invalid="!!errors.appearingStaffId"
          />
          <small v-if="errors.appearingStaffId" class="error">{{ errors.appearingStaffId }}</small>
        </label>
        <div class="wide row">
          <Button
            type="submit"
            label="Add listing"
            size="small"
            :loading="busy"
            :disabled="!form.listedOn"
          />
          <Button label="Cancel" size="small" text severity="secondary" @click="adding = false" />
        </div>
      </form>
      <ul class="list">
        <li v-for="h in hearings" :key="h.id" :class="{ past: h.status !== 'listed' }">
          <span class="grow">
            <strong>{{ labelOf(h.kind) }}</strong>
            {{ whenOf(h.listedOn, h.listedTime, h.timezone) }}
            <span class="hint small">
              {{
                [
                  h.location,
                  h.judicialOfficer,
                  h.appearingName && !canChoose(h) && `${h.appearingName} going`,
                ]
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
                v-if="canChoose(h)"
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
              <Button label="Heard" size="small" text @click="openDialog('hear', h)" />
              <Button label="Adjourn" size="small" text @click="openDialog('adjourn', h)" />
              <Button
                label="Vacate"
                size="small"
                text
                severity="danger"
                @click="openDialog('vacate', h)"
              />
            </span>
          </span>
          <Tag :value="labelOf(h.status)" :severity="severityOfHearing[h.status]" />
        </li>
        <li v-if="!hearings.length" class="hint">No listings yet.</li>
      </ul>
      <p v-if="hearings.some((h) => h.status === 'adjourned')" class="hint small">
        An adjournment never moves a deadline. Change those one by one, with their own source.
      </p>
      <Dialog
        :visible="!!ending"
        modal
        :header="ending ? `${words[ending.how]}: ${hearingLabel(ending.hearing.id)}` : ''"
        :style="{ width: 'min(34rem, 95vw)' }"
        @update:visible="closeDialog"
      >
        <form class="grid" @submit.prevent="saveEnding">
          <Message v-if="failure" severity="error" class="wide">{{ failure }}</Message>
          <template v-if="ending?.how === 'adjourn'">
            <label>
              New date
              <InputText v-model="end.listedOn" type="date" :invalid="!!errors.listedOn" />
              <small v-if="errors.listedOn" class="error">{{ errors.listedOn }}</small> </label
            ><label>
              Time
              <InputText v-model="end.listedTime" type="time" :invalid="!!errors.listedTime" />
              <small v-if="errors.listedTime" class="error">{{ errors.listedTime }}</small> </label
            ><label>
              Time zone
              <Select
                v-model="end.timezone"
                :options="ZONE_OPTIONS"
                option-label="label"
                option-value="value"
              />
            </label>
          </template>
          <label class="wide">
            {{ ending?.how === 'hear' ? 'Outcome' : 'Reason' }}
            <Textarea
              v-model="end.text"
              rows="2"
              auto-resize
              :invalid="!!errors.reason || !!errors.outcome"
            />
            <small v-if="errors.reason || errors.outcome" class="error">{{
              errors.reason || errors.outcome
            }}</small>
          </label>
          <p v-if="ending?.how === 'adjourn'" class="wide hint small">
            Deadlines on this proceeding are not moved. Review them separately.
          </p>
          <div class="wide">
            <Button
              v-if="ending"
              type="submit"
              :label="words[ending.how]"
              :severity="ending.how === 'vacate' ? 'danger' : undefined"
              :loading="busy"
              :disabled="ending.how === 'vacate' && !end.text.trim()"
            />
          </div>
        </form>
      </Dialog>
    </template>
  </Card>
</template>

<style scoped src="../proceeding.css"></style>
