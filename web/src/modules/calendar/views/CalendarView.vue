<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import Button from 'primevue/button'
import Dialog from 'primevue/dialog'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import SelectButton from 'primevue/selectbutton'
import MultiSelect from 'primevue/multiselect'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useConfirm } from 'primevue/useconfirm'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import {
  DEFAULT_ZONE,
  EVENT_KINDS,
  ZONE_OPTIONS,
  addDays,
  byDay,
  createEvent,
  deleteEvent,
  getEvent,
  iconOfType,
  isoDay,
  labelOf,
  listCalendar,
  localDay,
  updateEvent,
  whenOf,
  type CalendarEvent,
  type CalendarItem,
  type EventKind,
} from '../api'

/**
 * The firm's diary: appointments, legal deadlines and court listings for a
 * span of days, grouped by day. Each date shows in the zone it was set in.
 */
const auth = useAuthStore()
const route = useRoute()
const router = useRouter()
const confirm = useConfirm()

const canManage = computed(() => auth.can('calendar.manage'))

const items = ref<CalendarItem[]>([])
const loading = ref(false)
const failure = ref<string | null>(null)

const from = ref(isoDay(new Date()))
const span = ref(28)
const spanOptions = [
  { label: 'Week', value: 7 },
  { label: '4 weeks', value: 28 },
  { label: '3 months', value: 91 },
]
// The dashboard links here with ?whose=mine&kinds=hearing.
const whose = ref<'mine' | 'all'>(route.query.whose === 'mine' ? 'mine' : 'all')
const whoseOptions = [
  { label: 'Everything', value: 'all' },
  { label: 'Mine', value: 'mine' },
]
const kindOptions = computed(() => [
  { label: 'Appointments', value: 'event' },
  { label: 'Deadlines', value: 'deadline' },
  ...(auth.can('proceedings.view') ? [{ label: 'Hearings', value: 'hearing' }] : []),
])
const kinds = ref<string[]>(
  route.query.kinds === 'hearing' ? ['hearing'] : ['event', 'deadline', 'hearing'],
)

const days = computed(() => byDay(items.value))
const to = computed(() => addDays(from.value, span.value))

async function load() {
  loading.value = true
  failure.value = null
  try {
    items.value = await listCalendar({
      from: from.value,
      to: to.value,
      mine: whose.value === 'mine',
      kinds: kinds.value.join(','),
    })
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

onMounted(load)

function move(direction: 1 | -1) {
  from.value = addDays(from.value, direction * span.value)
  load()
}

function today() {
  from.value = isoDay(new Date())
  load()
}

const dayLabel = (date: string) => {
  return localDay(date).toLocaleDateString('en-AU', {
    weekday: 'long',
    day: 'numeric',
    month: 'long',
    year: 'numeric',
  })
}

function badgeOf(item: CalendarItem): { label: string; severity: string } | null {
  if (item.type === 'deadline') {
    if (item.status === 'unverified') return { label: 'Not verified', severity: 'warn' }
    if (item.status === 'met') return { label: 'Met', severity: 'success' }
    if (item.date < isoDay(new Date())) return { label: 'Overdue', severity: 'danger' }
    return null
  }
  if (item.type === 'hearing' && item.status !== 'listed')
    return { label: labelOf(item.status), severity: 'secondary' }
  return null
}

// ---- events -------------------------------------------------------------------------

const dialogOpen = ref(false)
const editing = ref<CalendarEvent | null>(null)
const saving = ref(false)
const errors = ref<Record<string, string>>({})
const blank = () => ({
  title: '',
  kind: 'appointment' as EventKind,
  startsOn: from.value,
  startsTime: '',
  endsOn: '',
  endsTime: '',
  timezone: DEFAULT_ZONE,
  location: '',
  description: '',
})
const form = reactive(blank())
const kindChoices = EVENT_KINDS.map((k) => ({ label: labelOf(k), value: k }))

function newEvent() {
  editing.value = null
  Object.assign(form, blank())
  errors.value = {}
  dialogOpen.value = true
}

async function openItem(item: CalendarItem) {
  if (item.type === 'deadline') return router.push({ name: 'deadline', params: { id: item.id } })
  if (item.type === 'hearing')
    return router.push({ name: 'proceeding', params: { id: item.proceedingId } })
  try {
    const found = await getEvent(item.id)
    editing.value = found
    Object.assign(form, {
      title: found.title,
      kind: found.kind,
      startsOn: found.startsOn,
      startsTime: found.startsTime,
      endsOn: found.endsOn,
      endsTime: found.endsTime,
      timezone: found.timezone,
      location: found.location,
      description: found.description,
    })
    errors.value = {}
    dialogOpen.value = true
  } catch (e) {
    failure.value = messageOf(e)
  }
}

async function save() {
  saving.value = true
  errors.value = {}
  try {
    if (editing.value)
      await updateEvent(editing.value.id, { ...form, version: editing.value.version })
    else await createEvent({ ...form })
    dialogOpen.value = false
    await load()
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (!Object.keys(errors.value).length) errors.value = { title: messageOf(e) }
  } finally {
    saving.value = false
  }
}

function remove() {
  const found = editing.value
  if (!found) return
  confirm.require({
    header: 'Delete appointment',
    message: `Delete “${found.title}”?`,
    icon: 'pi pi-exclamation-triangle',
    rejectProps: { label: 'Keep it', severity: 'secondary', text: true },
    acceptProps: { label: 'Delete', severity: 'danger' },
    accept: async () => {
      try {
        await deleteEvent(found.id)
        dialogOpen.value = false
        await load()
      } catch (e) {
        failure.value = messageOf(e)
      }
    },
  })
}
</script>

<template>
  <div class="page">
    <div class="head">
      <h1>Calendar</h1>
      <Button v-if="canManage" label="New appointment" icon="pi pi-plus" @click="newEvent" />
    </div>
    <p class="hint">
      Times show in the zone they were set in. A deadline in another state is marked with its zone.
    </p>

    <div class="filters">
      <Button icon="pi pi-chevron-left" text aria-label="Earlier" @click="move(-1)" />
      <InputText v-model="from" type="date" aria-label="From" @change="load" />
      <Button icon="pi pi-chevron-right" text aria-label="Later" @click="move(1)" />
      <Button label="Today" text @click="today" />
      <SelectButton
        v-model="span"
        :options="spanOptions"
        option-label="label"
        option-value="value"
        :allow-empty="false"
        aria-label="Span"
        @change="load"
      />
      <SelectButton
        v-model="whose"
        :options="whoseOptions"
        option-label="label"
        option-value="value"
        :allow-empty="false"
        aria-label="Whose"
        @change="load"
      />
      <MultiSelect
        v-model="kinds"
        :options="kindOptions"
        option-label="label"
        option-value="value"
        placeholder="Show"
        aria-label="Show"
        @change="load"
      />
    </div>

    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>
    <p v-if="loading" class="hint">Loading…</p>
    <p v-else-if="!days.length" class="hint">Nothing between {{ from }} and {{ to }}.</p>

    <section v-for="day in days" :key="day.date" class="day">
      <h2>{{ dayLabel(day.date) }}</h2>
      <ul>
        <li
          v-for="item in day.items"
          :key="`${item.type}-${item.id}`"
          :class="['item', item.type]"
          @click="openItem(item)"
        >
          <i :class="iconOfType[item.type]" aria-hidden="true" />
          <span class="time">{{ item.time || 'Any time' }}</span>
          <span class="what">
            <strong>{{ item.title }}</strong>
            <span class="hint small">
              {{
                [
                  labelOf(item.kind),
                  item.matterNumber,
                  item.detail,
                  item.location,
                  item.timezone !== DEFAULT_ZONE
                    ? whenOf('', '', item.timezone) || item.timezone
                    : '',
                ]
                  .filter(Boolean)
                  .join(' · ')
              }}
            </span>
          </span>
          <Tag
            v-if="badgeOf(item)"
            :value="badgeOf(item)!.label"
            :severity="badgeOf(item)!.severity"
          />
        </li>
      </ul>
    </section>

    <Dialog
      v-model:visible="dialogOpen"
      modal
      :header="editing ? 'Appointment' : 'New appointment'"
      :style="{ width: 'min(40rem, 95vw)' }"
    >
      <form class="grid" @submit.prevent="save">
        <label class="wide">
          Title
          <InputText v-model="form.title" :invalid="!!errors.title" :disabled="!canManage" />
          <small v-if="errors.title" class="error">{{ errors.title }}</small>
        </label>
        <label>
          Kind
          <Select
            v-model="form.kind"
            :options="kindChoices"
            option-label="label"
            option-value="value"
            :disabled="!canManage"
          />
        </label>
        <label>
          Time zone
          <Select
            v-model="form.timezone"
            :options="ZONE_OPTIONS"
            option-label="label"
            option-value="value"
            :disabled="!canManage"
          />
        </label>
        <label>
          Starts
          <InputText
            v-model="form.startsOn"
            type="date"
            :invalid="!!errors.startsOn"
            :disabled="!canManage"
          />
          <small v-if="errors.startsOn" class="error">{{ errors.startsOn }}</small>
        </label>
        <label>
          At
          <InputText
            v-model="form.startsTime"
            type="time"
            :invalid="!!errors.startsTime"
            :disabled="!canManage"
          />
          <small v-if="errors.startsTime" class="error">{{ errors.startsTime }}</small>
        </label>
        <label>
          Ends
          <InputText
            v-model="form.endsOn"
            type="date"
            :invalid="!!errors.endsOn"
            :disabled="!canManage"
          />
          <small v-if="errors.endsOn" class="error">{{ errors.endsOn }}</small>
        </label>
        <label>
          At
          <InputText
            v-model="form.endsTime"
            type="time"
            :invalid="!!errors.endsTime"
            :disabled="!canManage"
          />
          <small v-if="errors.endsTime" class="error">{{ errors.endsTime }}</small>
        </label>
        <label class="wide">
          Location
          <InputText v-model="form.location" :disabled="!canManage" />
        </label>
        <label class="wide">
          Notes
          <Textarea v-model="form.description" rows="3" auto-resize :disabled="!canManage" />
        </label>
        <div v-if="canManage" class="wide actions">
          <Button type="submit" label="Save" :loading="saving" />
          <Button
            v-if="editing"
            label="Delete"
            severity="danger"
            text
            icon="pi pi-trash"
            @click="remove"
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
  align-items: center;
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
.filters {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
  margin-bottom: 1rem;
}
.day h2 {
  font-size: 1rem;
  margin: 1.25rem 0 0.5rem;
  padding-bottom: 0.25rem;
  border-bottom: 1px solid var(--p-content-border-color);
}
.day ul {
  list-style: none;
  padding: 0;
  margin: 0;
}
.item {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  padding: 0.5rem;
  cursor: pointer;
  border-radius: var(--p-content-border-radius);
}
.item:hover {
  background: var(--p-content-hover-background);
}
.item.deadline i {
  color: var(--p-red-500);
}
.item.hearing i {
  color: var(--p-primary-color);
}
.time {
  width: 5rem;
  font-variant-numeric: tabular-nums;
}
.what {
  flex: 1;
  display: flex;
  flex-direction: column;
}
.grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.75rem;
}
.grid label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.wide {
  grid-column: 1 / -1;
}
.actions {
  display: flex;
  gap: 0.5rem;
}
.error {
  color: var(--p-red-500);
}
</style>
