<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import Dialog from 'primevue/dialog'
import InputText from 'primevue/inputtext'
import InputNumber from 'primevue/inputnumber'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import { useToast } from 'primevue/usetoast'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import { listStaff, type StaffMember } from '@/modules/admin/api'
import {
  DEADLINE_KINDS,
  SOURCE_TYPES,
  ZONE_OPTIONS,
  actOnDeadline,
  canVerify,
  deadlineBadge,
  getDeadline,
  labelOf,
  reopenDeadline,
  rescheduleDeadline,
  updateDeadline,
  vacateDeadline,
  whenOf,
  zoneLabel,
  type Deadline,
  type DeadlineAction,
  type DeadlineKind,
  type SourceType,
} from '../api'

/**
 * One legal deadline: its date and where the date came from, who checked
 * it, and every change to the date with the reason for it.
 */
const props = defineProps<{ id: string }>()

const auth = useAuthStore()
const toast = useToast()

const deadline = ref<Deadline | null>(null)
const loading = ref(false)
const failure = ref<string | null>(null)
const actionError = ref<string | null>(null)
const busy = ref(false)
const staff = ref<StaffMember[]>([])

const canManage = computed(() => auth.can('calendar.manage'))
const isOpen = computed(() => deadline.value?.status === 'open')
const editable = computed(() => canManage.value && isOpen.value)
const badge = computed(() => (deadline.value ? deadlineBadge(deadline.value) : null))
const mayVerify = computed(
  () => !!deadline.value && canVerify(deadline.value, auth.user?.id ?? 0, auth.can),
)
const setItMyself = computed(
  () =>
    !!deadline.value &&
    auth.can('deadlines.verify') &&
    isOpen.value &&
    !deadline.value.verified &&
    deadline.value.dateSetByUserId === auth.user?.id,
)

const kindOptions = DEADLINE_KINDS.map((k) => ({ label: labelOf(k), value: k }))
const sourceOptions = SOURCE_TYPES.map((s) => ({ label: labelOf(s), value: s }))
const staffOptions = computed(() => staff.value.map((s) => ({ label: s.displayName, value: s.id })))

const form = reactive({
  title: '',
  kind: 'court' as DeadlineKind,
  description: '',
  sourceType: 'court_order' as SourceType,
  sourceReference: '',
  remindDaysBefore: null as number | null,
  responsibleStaffId: null as number | null,
})
const errors = ref<Record<string, string>>({})

function show(found: Deadline) {
  deadline.value = found
  Object.assign(form, {
    title: found.title,
    kind: found.kind,
    description: found.description,
    sourceType: found.sourceType,
    sourceReference: found.sourceReference,
    remindDaysBefore: found.remindDaysBefore === '' ? null : found.remindDaysBefore,
    responsibleStaffId: found.responsibleStaffId === '' ? null : found.responsibleStaffId,
  })
  errors.value = {}
}

async function load() {
  loading.value = true
  failure.value = null
  try {
    show(await getDeadline(Number(props.id)))
    const staffPage = auth.can('staff.view') ? await listStaff(1, 100) : null
    staff.value = (staffPage?.items ?? []).filter((s) => s.status === 'active')
  } catch (e) {
    failure.value = messageOf(e)
    deadline.value = null
  } finally {
    loading.value = false
  }
}

watch(() => props.id, load, { immediate: true })

function explain(e: unknown) {
  actionError.value = isStale(e)
    ? 'Someone else changed this deadline. Reload it to see their changes.'
    : messageOf(e)
}

async function save() {
  if (!deadline.value) return
  busy.value = true
  errors.value = {}
  actionError.value = null
  try {
    show(
      await updateDeadline(deadline.value.id, {
        title: form.title,
        kind: form.kind,
        description: form.description,
        sourceType: form.sourceType,
        sourceReference: form.sourceReference,
        remindDaysBefore: form.remindDaysBefore ?? '',
        responsibleStaffId: form.responsibleStaffId ?? 0,
        version: deadline.value.version,
      }),
    )
    toast.add({ severity: 'success', summary: 'Deadline saved', life: 2500 })
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    explain(e)
  } finally {
    busy.value = false
  }
}

async function act(action: DeadlineAction) {
  if (!deadline.value) return
  busy.value = true
  actionError.value = null
  try {
    await actOnDeadline(deadline.value.id, action, deadline.value.version)
    show(await getDeadline(deadline.value.id))
  } catch (e) {
    explain(e)
  } finally {
    busy.value = false
  }
}

// ---- reschedule and vacate: each needs a reason --------------------------------------

const moving = ref(false)
const move = reactive({ dueOn: '', dueTime: '', timezone: '', reason: '', sourceReference: '' })
const moveErrors = ref<Record<string, string>>({})

function startMove() {
  if (!deadline.value) return
  Object.assign(move, {
    dueOn: deadline.value.dueOn,
    dueTime: deadline.value.dueTime,
    timezone: deadline.value.timezone,
    reason: '',
    sourceReference: '',
  })
  moveErrors.value = {}
  moving.value = true
}

async function saveMove() {
  if (!deadline.value) return
  busy.value = true
  moveErrors.value = {}
  try {
    await rescheduleDeadline(deadline.value.id, { ...move }, deadline.value.version)
    moving.value = false
    show(await getDeadline(deadline.value.id))
    toast.add({ severity: 'success', summary: 'New date recorded', life: 2500 })
  } catch (e) {
    moveErrors.value = fieldErrorsOf(e)
    if (!Object.keys(moveErrors.value).length) moveErrors.value = { reason: messageOf(e) }
  } finally {
    busy.value = false
  }
}

// Vacating and reopening each need a reason.
const closing = ref<'vacate' | 'reopen' | null>(null)
const vacateReason = ref('')
const vacateError = ref('')

function startClosing(mode: 'vacate' | 'reopen') {
  closing.value = mode
  vacateReason.value = ''
  vacateError.value = ''
}

async function saveVacate() {
  if (!deadline.value || !closing.value) return
  busy.value = true
  vacateError.value = ''
  try {
    const run = closing.value === 'vacate' ? vacateDeadline : reopenDeadline
    await run(deadline.value.id, vacateReason.value, deadline.value.version)
    closing.value = null
    vacateReason.value = ''
    show(await getDeadline(deadline.value.id))
  } catch (e) {
    vacateError.value = fieldErrorsOf(e).reason ?? messageOf(e)
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <div class="page">
    <Message v-if="failure" severity="error">{{ failure }}</Message>
    <p v-else-if="loading && !deadline" class="hint">Loading…</p>

    <template v-if="deadline">
      <div class="head">
        <div>
          <h1>{{ deadline.title }}</h1>
          <p class="hint">
            <RouterLink :to="{ name: 'matter', params: { id: deadline.matterId } }">
              {{ deadline.matterNumber }} {{ deadline.matterTitle }}
            </RouterLink>
            <template v-if="deadline.proceedingId">
              ·
              <RouterLink :to="{ name: 'proceeding', params: { id: deadline.proceedingId } }">
                {{ deadline.proceedingTitle }}
              </RouterLink>
            </template>
          </p>
        </div>
        <div class="tags">
          <Tag v-if="badge" :value="badge.label" :severity="badge.severity" />
          <Tag v-if="deadline.verified" value="Verified" severity="success" />
          <Tag v-else-if="isOpen" value="Not verified" severity="warn" />
        </div>
      </div>

      <Message v-if="actionError" severity="error" @close="actionError = null">
        {{ actionError }}
      </Message>

      <div class="columns">
        <Card>
          <template #title>Date</template>
          <template #content>
            <p class="due">{{ whenOf(deadline.dueOn, deadline.dueTime, deadline.timezone, '') }}</p>
            <dl>
              <dt>Time zone</dt>
              <dd>{{ zoneLabel(deadline.timezone) }}</dd>
              <dt>Source</dt>
              <dd>{{ labelOf(deadline.sourceType) }}: {{ deadline.sourceReference }}</dd>
              <dt v-if="deadline.originalDueOn !== deadline.dueOn">First entered as</dt>
              <dd v-if="deadline.originalDueOn !== deadline.dueOn">{{ deadline.originalDueOn }}</dd>
              <dt>Verified</dt>
              <dd>
                <template v-if="deadline.verified">
                  by {{ deadline.verifiedBy }} on {{ deadline.verifiedAt.slice(0, 10) }}
                </template>
                <template v-else>Not yet</template>
              </dd>
              <template v-if="deadline.status === 'vacated'">
                <dt>Vacated</dt>
                <dd>{{ deadline.closedReason }}</dd>
              </template>
              <template v-if="deadline.status === 'met'">
                <dt>Met</dt>
                <dd>{{ deadline.completedAt.slice(0, 10) }} by {{ deadline.completedBy }}</dd>
              </template>
            </dl>
            <p v-if="setItMyself" class="hint small">
              You entered this date, so someone else must verify it.
            </p>

            <div class="actions">
              <Button
                v-if="mayVerify"
                label="Verify"
                icon="pi pi-check"
                :loading="busy"
                @click="act('verify')"
              />
              <template v-if="editable">
                <Button
                  label="Change date"
                  icon="pi pi-calendar"
                  severity="secondary"
                  @click="startMove"
                />
                <Button
                  label="Mark met"
                  icon="pi pi-check-circle"
                  severity="success"
                  outlined
                  :loading="busy"
                  @click="act('complete')"
                />
                <Button
                  label="Vacate"
                  icon="pi pi-times"
                  severity="danger"
                  text
                  @click="startClosing('vacate')"
                />
              </template>
              <Button
                v-if="canManage && !isOpen"
                label="Reopen"
                icon="pi pi-replay"
                severity="secondary"
                :loading="busy"
                @click="startClosing('reopen')"
              />
            </div>
          </template>
        </Card>

        <Card>
          <template #title>Details</template>
          <template #content>
            <form class="grid" @submit.prevent="save">
              <label class="wide">
                Title
                <InputText v-model="form.title" :invalid="!!errors.title" :disabled="!editable" />
                <small v-if="errors.title" class="error">{{ errors.title }}</small>
              </label>
              <label>
                Kind
                <Select
                  v-model="form.kind"
                  :options="kindOptions"
                  option-label="label"
                  option-value="value"
                  :disabled="!editable"
                />
              </label>
              <label>
                Source
                <Select
                  v-model="form.sourceType"
                  :options="sourceOptions"
                  option-label="label"
                  option-value="value"
                  :disabled="!editable"
                />
              </label>
              <label class="wide">
                Source reference
                <InputText
                  v-model="form.sourceReference"
                  placeholder="Order 3 of 12 March, UCPR r 14.3, clause 9.2"
                  :invalid="!!errors.sourceReference"
                  :disabled="!editable"
                />
                <small v-if="errors.sourceReference" class="error">{{
                  errors.sourceReference
                }}</small>
                <small v-else class="hint">
                  Changing the source clears verification and is kept in the history.
                </small>
              </label>
              <label>
                Remind days before
                <InputNumber
                  v-model="form.remindDaysBefore"
                  :min="0"
                  :max="365"
                  :disabled="!editable"
                />
              </label>
              <label>
                Responsible
                <Select
                  v-model="form.responsibleStaffId"
                  :options="staffOptions"
                  option-label="label"
                  option-value="value"
                  show-clear
                  placeholder="Nobody"
                  :disabled="!editable || !staffOptions.length"
                />
                <small v-if="errors.responsibleStaffId" class="error">{{
                  errors.responsibleStaffId
                }}</small>
              </label>
              <label class="wide">
                Notes
                <Textarea v-model="form.description" rows="3" auto-resize :disabled="!editable" />
              </label>
              <div v-if="editable" class="wide">
                <Button type="submit" label="Save" :loading="busy" />
              </div>
            </form>
          </template>
        </Card>
      </div>

      <Card>
        <template #title>History of the date</template>
        <template #content>
          <DataTable :value="deadline.revisions ?? []" data-key="id" size="small">
            <Column header="When">
              <template #body="{ data }">{{
                data.changedAt.slice(0, 16).replace('T', ' ')
              }}</template>
            </Column>
            <Column header="From">
              <template #body="{ data }">
                {{
                  data.previousDueOn
                    ? whenOf(
                        data.previousDueOn,
                        data.previousDueTime,
                        data.previousTimezone || data.timezone,
                        '',
                      )
                    : '(entered)'
                }}
              </template>
            </Column>
            <Column header="To">
              <template #body="{ data }">
                {{ whenOf(data.newDueOn, data.newDueTime, data.timezone, '') }}
              </template>
            </Column>
            <Column field="reason" header="Reason" />
            <Column header="Source">
              <template #body="{ data }">
                <span v-if="data.previousSource" class="hint small"
                  >{{ data.previousSource }} →
                </span>
                {{ data.sourceReference }}
              </template>
            </Column>
            <Column field="changedBy" header="By" />
          </DataTable>
        </template>
      </Card>
    </template>

    <Dialog
      v-model:visible="moving"
      modal
      header="Change the date"
      :style="{ width: 'min(36rem, 95vw)' }"
    >
      <form class="grid" @submit.prevent="saveMove">
        <label>
          New date
          <InputText v-model="move.dueOn" type="date" :invalid="!!moveErrors.dueOn" />
          <small v-if="moveErrors.dueOn" class="error">{{ moveErrors.dueOn }}</small>
        </label>
        <label>
          Time (optional)
          <InputText v-model="move.dueTime" type="time" :invalid="!!moveErrors.dueTime" />
          <small v-if="moveErrors.dueTime" class="error">{{ moveErrors.dueTime }}</small>
        </label>
        <label class="wide">
          Time zone
          <Select
            v-model="move.timezone"
            :options="ZONE_OPTIONS"
            option-label="label"
            option-value="value"
          />
        </label>
        <label class="wide">
          Reason
          <Textarea v-model="move.reason" rows="2" auto-resize :invalid="!!moveErrors.reason" />
          <small v-if="moveErrors.reason" class="error">{{ moveErrors.reason }}</small>
        </label>
        <label class="wide">
          New source reference (optional)
          <InputText v-model="move.sourceReference" placeholder="Order 2 of 4 June" />
        </label>
        <p class="wide hint small">
          The old date is kept in the history, and the new one must be verified again.
        </p>
        <div class="wide">
          <Button type="submit" label="Record new date" :loading="busy" />
        </div>
      </form>
    </Dialog>

    <Dialog
      :visible="closing !== null"
      modal
      :header="closing === 'vacate' ? 'Vacate deadline' : 'Reopen deadline'"
      :style="{ width: 'min(32rem, 95vw)' }"
      @update:visible="closing = null"
    >
      <form class="stack" @submit.prevent="saveVacate">
        <label>
          {{ closing === 'vacate' ? 'Why it no longer applies' : 'Why it is open again' }}
          <Textarea v-model="vacateReason" rows="2" auto-resize :invalid="!!vacateError" />
          <small v-if="vacateError" class="error">{{ vacateError }}</small>
        </label>
        <div>
          <Button
            type="submit"
            :label="closing === 'vacate' ? 'Vacate' : 'Reopen'"
            :severity="closing === 'vacate' ? 'danger' : 'secondary'"
            :loading="busy"
          />
        </div>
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
  margin: 0.25rem 0 1rem;
}
.small {
  font-size: 0.875rem;
}
.tags {
  display: flex;
  gap: 0.35rem;
}
.columns {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(22rem, 1fr));
  gap: 1rem;
  margin-bottom: 1rem;
}
.due {
  font-size: 1.5rem;
  font-weight: 600;
  margin: 0 0 0.75rem;
}
dl {
  display: grid;
  grid-template-columns: max-content 1fr;
  gap: 0.35rem 1rem;
  margin: 0 0 1rem;
}
dt {
  color: var(--p-text-muted-color);
}
dd {
  margin: 0;
}
.actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
}
.grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.75rem;
}
.grid label,
.stack label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.stack {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}
.wide {
  grid-column: 1 / -1;
}
.error {
  color: var(--p-red-500);
}
</style>
