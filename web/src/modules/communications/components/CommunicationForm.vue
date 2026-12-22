<script setup lang="ts">
import { computed, reactive, ref } from 'vue'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Message from 'primevue/message'
import Select from 'primevue/select'
import Textarea from 'primevue/textarea'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import type { Matter } from '@/modules/matters/api'
import {
  KIND_LABELS,
  forTimeBox,
  peopleOf,
  personFrom,
  recordCommunication,
  typedAs,
  type Communication,
  type CommunicationKind,
  type Direction,
  type Person,
  type PersonRole,
} from '../api'
import PeopleBoxes from './PeopleBoxes.vue'

/**
 * Record a phone call, a file note, or an email there is no file of. With
 * `corrects`, starts from that entry and saves a new one in its place.
 */
const props = defineProps<{
  matter: Matter
  kind: CommunicationKind
  corrects?: Communication | null
}>()
const emit = defineEmits<{ saved: [entry: Communication]; cancel: [] }>()

const auth = useAuthStore()
const old = props.corrects ?? null

const known = peopleOf(props.matter)
/** The matter's people, the firm's team on it, and whoever is signed in. */
const choices = [
  ...new Set([
    ...known.map((k) => k.name),
    ...props.matter.team.map((t) => t.name),
    ...(auth.user ? [auth.user.name] : []),
  ]),
]

const boxesFor = (role: PersonRole, start = ''): string[] => {
  const had = old?.participants.filter((p) => p.role === role).map(typedAs) ?? []
  return had.length ? had : [old ? '' : start]
}
const client = known[0]?.name ?? ''
const me = auth.user?.name ?? ''

const form = reactive({
  direction: (old?.direction || 'incoming') as Direction,
  occurredAt: old ? old.occurredLocal.replace(' ', 'T') : forTimeBox(),
  durationMinutes: old ? String(old.durationMinutes) : '',
  subject: old?.subject ?? '',
  body: old?.body ?? '',
})
const people = reactive<Record<PersonRole, string[]>>({
  from: boxesFor('from', client),
  to: boxesFor('to', me),
  cc: boxesFor('cc'),
  bcc: boxesFor('bcc'),
  spoke_with: boxesFor('spoke_with', client),
  present: boxesFor('present', client),
})

const WAYS: Record<'email' | 'call', { label: string; value: Direction }[]> = {
  email: [
    { label: 'Received by us', value: 'incoming' },
    { label: 'Sent by us', value: 'outgoing' },
  ],
  call: [
    { label: 'They rang us', value: 'incoming' },
    { label: 'We rang them', value: 'outgoing' },
  ],
}
const ROLES: Record<CommunicationKind, { role: PersonRole; label: string }[]> = {
  email: [
    { role: 'from', label: 'From' },
    { role: 'to', label: 'To' },
    { role: 'cc', label: 'Copied to' },
  ],
  call: [{ role: 'spoke_with', label: 'Spoke with' }],
  file_note: [{ role: 'present', label: 'Who was there' }],
}
// Only when a corrected email has some: a blind copy is rarely known otherwise.
const roles = computed(() =>
  props.kind === 'email' && old?.participants.some((p) => p.role === 'bcc')
    ? [...ROLES.email, { role: 'bcc' as const, label: 'Blind copied to' }]
    : ROLES[props.kind],
)
const bodyLabel = {
  email: 'What it said',
  call: 'What was said or agreed',
  file_note: 'Note',
}

/** Turning an email round swaps who wrote it, unless someone has typed a name of their own. */
function turned() {
  if (props.kind !== 'email' || old) return
  const starts = [client, me]
  const untouched = [...people.from, ...people.to].every((p) => starts.includes(p))
  if (untouched) [people.from, people.to] = [people.to, people.from]
}

const errors = ref<Record<string, string>>({})
const failure = ref<string | null>(null)
const busy = ref(false)

async function save() {
  busy.value = true
  errors.value = {}
  failure.value = null
  try {
    const entry = await recordCommunication({
      matterId: props.matter.id,
      kind: props.kind,
      direction: props.kind === 'file_note' ? undefined : form.direction,
      occurredAt: form.occurredAt.replace('T', ' '),
      subject: form.subject,
      body: form.body,
      durationMinutes:
        props.kind === 'call' && form.durationMinutes ? Number(form.durationMinutes) : '',
      participants: roles.value.flatMap(({ role }) =>
        people[role]
          .map((typed) => personFrom(typed, role, known))
          .filter((one): one is Person => one !== null),
      ),
      correctsId: old?.id,
    })
    emit('saved', entry)
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    // Beside its box when it is about one.
    if (!Object.keys(errors.value).length) failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <form class="grid" @submit.prevent="save">
    <h3 class="wide">{{ old ? 'Correct' : 'Record' }} {{ KIND_LABELS[kind].toLowerCase() }}</h3>
    <p v-if="old" class="wide hint">
      This is saved as a new entry. The one of {{ old.occurredLocal }} stays on the record, marked
      as corrected.
    </p>

    <label v-if="kind !== 'file_note'">
      Direction
      <Select
        v-model="form.direction"
        :options="WAYS[kind]"
        aria-label="Direction"
        option-label="label"
        option-value="value"
        :invalid="!!errors.direction"
        @update:model-value="turned"
      />
      <small v-if="errors.direction" class="error">{{ errors.direction }}</small>
    </label>
    <label>
      When
      <InputText
        v-model="form.occurredAt"
        type="datetime-local"
        required
        :invalid="!!errors.occurredAt"
      />
      <small v-if="errors.occurredAt" class="error">{{ errors.occurredAt }}</small>
    </label>
    <label v-if="kind === 'call'">
      Minutes (optional)
      <InputText
        v-model="form.durationMinutes"
        type="number"
        min="0"
        max="9999"
        :invalid="!!errors.durationMinutes"
      />
      <small v-if="errors.durationMinutes" class="error">{{ errors.durationMinutes }}</small>
    </label>

    <PeopleBoxes
      v-for="r in roles"
      :key="r.role"
      v-model="people[r.role]"
      :label="r.label"
      :choices="choices"
      :invalid="!!errors.participants"
    />
    <small v-if="errors.participants" class="error wide">{{ errors.participants }}</small>

    <label class="wide">
      Subject
      <InputText v-model="form.subject" maxlength="500" :invalid="!!errors.subject" />
      <small v-if="errors.subject" class="error">{{ errors.subject }}</small>
    </label>
    <label class="wide">
      {{ bodyLabel[kind] }}
      <Textarea v-model="form.body" rows="5" auto-resize :invalid="!!errors.body" />
      <small v-if="errors.body" class="error">{{ errors.body }}</small>
    </label>

    <Message v-if="failure" class="wide" severity="error">{{ failure }}</Message>
    <div class="wide row">
      <Button type="submit" label="Save" size="small" :loading="busy" />
      <Button label="Cancel" size="small" text severity="secondary" @click="emit('cancel')" />
    </div>
  </form>
</template>

<style scoped>
h3 {
  margin: 0;
  font-size: 1rem;
}
.hint {
  color: var(--p-text-muted-color);
  margin: 0;
}
.grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(16rem, 1fr));
  gap: 0.75rem;
  margin-top: 0.75rem;
}
.grid label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.wide {
  grid-column: 1 / -1;
}
.row {
  display: flex;
  gap: 0.5rem;
}
.error {
  color: var(--p-red-500);
}
</style>
