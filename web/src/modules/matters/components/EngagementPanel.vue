<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import MultiSelect from 'primevue/multiselect'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import { sydneyToday } from '@/modules/trust/api'
import AcceptanceEvidence from '@/modules/documents/components/AcceptanceEvidence.vue'
import { listEvidence, type EngagementDocument } from '@/modules/documents/api'
import {
  ACCEPTANCE_METHODS,
  acceptEngagement,
  createEngagement,
  finishEngagement,
  headlineOf,
  labelOf,
  listEngagements,
  updateEngagement,
  type AcceptanceMethod,
  type Engagement,
  type EngagementStatus,
  type Matter,
  type MatterHeadline,
} from '../api'

/**
 * What the firm was engaged to do on this matter, what it was not, and each
 * client's acceptance. Information only: nothing here stops work, and
 * whether an engagement is adequate is the firm's judgement.
 */
const props = defineProps<{ matter: Matter }>()
const emit = defineEmits<{ changed: [] }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('matters.manage'))

const engagements = ref<Engagement[]>([])
const evidence = ref<EngagementDocument[]>([])
const loaded = ref(false)
const failure = ref<string | null>(null)
const errors = ref<Record<string, string>>({})
const busy = ref(false)

/** The form on show, and the engagement it is about (for `write`, the draft being edited). */
const mode = ref<'none' | 'write' | 'accept' | 'finish'>('none')
const subject = ref<Engagement | null>(null)

async function load() {
  const matterId = props.matter.id
  try {
    const [found, letters] = await Promise.all([
      listEngagements(matterId),
      auth.can('documents.view') ? listEvidence(matterId) : [],
    ])
    if (matterId !== props.matter.id) return
    engagements.value = found
    evidence.value = letters
    loaded.value = true
  } catch (e) {
    failure.value = messageOf(e)
  }
}

function close() {
  mode.value = 'none'
  subject.value = null
  errors.value = {}
}

// The matter is read again after every change, its clients included.
watch(() => props.matter, load, { immediate: true })
watch(() => props.matter.id, close)

async function run(step: () => Promise<unknown>) {
  busy.value = true
  failure.value = null
  errors.value = {}
  try {
    await step()
    close()
    emit('changed')
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    failure.value = messageOf(e)
    await load()
  } finally {
    busy.value = false
  }
}

const isCurrent = (e: Engagement) => ['draft', 'partly_accepted', 'accepted'].includes(e.status)
const noneAccepted = computed(
  () => loaded.value && !engagements.value.some((e) => e.status === 'accepted'),
)
const severity = (status: EngagementStatus) =>
  status === 'accepted'
    ? 'success'
    : status === 'partly_accepted'
      ? 'warn'
      : status === 'draft'
        ? 'info'
        : 'secondary'
const titleOf = (id: number | '') => engagements.value.find((e) => e.id === id)?.title

// ---- write: a new engagement, a replacement, or an edited draft --------------------------

const form = reactive({
  title: '',
  scope: '',
  exclusions: '',
  otherMatterIds: [] as number[],
  replacesEngagementId: 0,
})

/** Matters linked to this one, which the same engagement may also cover. */
const otherMatters = computed(() => {
  const linked: MatterHeadline[] = [
    ...('id' in props.matter.parent ? [props.matter.parent as MatterHeadline] : []),
    ...props.matter.children,
    ...props.matter.related,
    ...(subject.value?.matters ?? []),
  ].filter((m) => m.id !== props.matter.id && m.status !== 'closed')
  return [...new Map(linked.map((m) => [m.id, { label: headlineOf(m), value: m.id }])).values()]
})

function write(from: Engagement | null, replace = false) {
  close()
  subject.value = from
  Object.assign(form, {
    title: from?.title ?? 'Engagement',
    scope: from?.scope ?? '',
    exclusions: from?.exclusions ?? '',
    otherMatterIds: (from?.matters ?? [])
      .filter((m) => m.id !== props.matter.id && m.status !== 'closed')
      .map((m) => m.id),
    replacesEngagementId: replace ? (from?.id ?? 0) : 0,
  })
  mode.value = 'write'
}

const save = () =>
  run(() => {
    const input = {
      title: form.title,
      scope: form.scope,
      exclusions: form.exclusions,
      matterIds: [props.matter.id, ...form.otherMatterIds],
    }
    if (subject.value && !form.replacesEngagementId) {
      return updateEngagement(subject.value.id, { ...input, version: subject.value.version })
    }
    return createEngagement({
      ...input,
      replacesEngagementId: form.replacesEngagementId || undefined,
    })
  })

// ---- accept and finish -------------------------------------------------------------------

const methodOptions = ACCEPTANCE_METHODS.map((m) => ({ label: labelOf(m), value: m }))
const acceptance = reactive({
  clientId: 0,
  acceptedOn: sydneyToday(),
  acceptanceMethod: 'signed' as AcceptanceMethod,
  acceptedByName: '',
  authorityNote: '',
  evidenceNote: '',
})
const reason = ref('')

function startAccept(e: Engagement) {
  close()
  subject.value = e
  Object.assign(acceptance, {
    clientId: e.outstanding[0]?.clientId ?? 0,
    acceptedOn: sydneyToday(),
    acceptanceMethod: 'signed',
    acceptedByName: '',
    authorityNote: '',
    evidenceNote: '',
  })
  mode.value = 'accept'
}
function startFinish(e: Engagement) {
  close()
  subject.value = e
  reason.value = ''
  mode.value = 'finish'
}

const saveAcceptance = () =>
  run(async () => {
    if (!subject.value) return
    await acceptEngagement(subject.value.id, { ...acceptance, version: subject.value.version })
  })
const saveFinish = () =>
  run(async () => {
    if (!subject.value) return
    await finishEngagement(subject.value.id, reason.value, subject.value.version)
  })
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Engagement</span>
        <div v-if="canManage && mode === 'none' && matter.status !== 'closed'" class="actions">
          <Button
            label="New engagement"
            size="small"
            severity="secondary"
            outlined
            @click="write(null)"
          />
        </div>
      </div>
    </template>
    <template #content>
      <p v-if="noneAccepted" class="hint">No accepted engagement recorded for this matter.</p>

      <ul class="records">
        <li v-for="e in engagements" :key="e.id">
          <div class="row">
            <strong>{{ e.title }}</strong>
            <Tag :value="labelOf(e.status)" :severity="severity(e.status)" />
            <span class="hint small">by {{ e.createdByName }}, {{ e.createdAt.slice(0, 10) }}</span>
          </div>
          <p class="pre">{{ e.scope }}</p>
          <p v-if="e.exclusions" class="pre"><strong>Not included:</strong> {{ e.exclusions }}</p>
          <div v-if="e.matters.length > 1" class="hint small">
            Covers {{ e.matters.map(headlineOf).join(', ') }}
          </div>
          <div v-if="titleOf(e.replacesEngagementId)" class="hint small">
            Replaces {{ titleOf(e.replacesEngagementId) }}
          </div>
          <div v-for="a in e.acceptances" :key="a.id" class="small">
            Accepted by {{ a.clientName }} on {{ a.acceptedOn }} ({{ labelOf(a.acceptanceMethod) }})
            <span v-if="a.acceptedByName" class="hint">through {{ a.acceptedByName }}</span>
            <span v-if="a.authorityNote" class="hint"> · {{ a.authorityNote }}</span>
            <span v-if="a.evidenceNote" class="hint"> · {{ a.evidenceNote }}</span>
            <AcceptanceEvidence
              v-if="auth.can('documents.view')"
              :matter-id="matter.id"
              :acceptance="a"
              :links="evidence.filter((l) => l.acceptanceId === a.id)"
              @changed="emit('changed')"
            />
          </div>
          <div v-if="isCurrent(e) && e.outstanding.length" class="small">
            Waiting for {{ e.outstanding.map((c) => c.name).join(', ') }}
          </div>
          <div v-if="e.endedReason" class="hint small">
            Ended {{ e.endedOn }}: {{ e.endedReason }}
          </div>
          <div v-if="canManage && isCurrent(e) && mode === 'none'" class="row">
            <Button
              v-if="e.outstanding.length"
              label="Record acceptance"
              text
              size="small"
              @click="startAccept(e)"
            />
            <Button
              v-if="e.status === 'draft' && matter.status !== 'closed'"
              label="Edit"
              text
              size="small"
              @click="write(e)"
            />
            <Button
              v-if="e.status !== 'draft' && matter.status !== 'closed'"
              label="Replace"
              text
              size="small"
              @click="write(e, true)"
            />
            <Button
              label="End"
              text
              size="small"
              severity="secondary"
              :aria-label="`End ${e.title}`"
              @click="startFinish(e)"
            />
          </div>
        </li>
      </ul>

      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <form v-if="mode === 'write'" class="grid" @submit.prevent="save">
        <label class="wide">
          Title
          <InputText v-model="form.title" maxlength="255" :invalid="!!errors.title" />
          <small v-if="errors.title" class="error">{{ errors.title }}</small>
        </label>
        <label class="wide">
          What the firm will do
          <Textarea v-model="form.scope" rows="4" auto-resize :invalid="!!errors.scope" />
          <small v-if="errors.scope" class="error">{{ errors.scope }}</small>
        </label>
        <label class="wide">
          What is not included
          <Textarea v-model="form.exclusions" rows="2" auto-resize />
        </label>
        <label v-if="otherMatters.length" class="wide">
          Also covers (linked matters for the same clients)
          <MultiSelect
            v-model="form.otherMatterIds"
            :options="otherMatters"
            option-label="label"
            option-value="value"
            :invalid="!!errors.matterIds"
          />
        </label>
        <small v-if="errors.matterIds" class="error wide">{{ errors.matterIds }}</small>
        <p v-if="form.replacesEngagementId" class="wide hint small">
          The earlier engagement stays in force until every client has accepted this one.
        </p>
        <div class="wide row">
          <Button type="submit" label="Save draft" size="small" :loading="busy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="close" />
        </div>
      </form>

      <form v-if="mode === 'accept' && subject" class="grid" @submit.prevent="saveAcceptance">
        <label>
          Client
          <Select
            v-model="acceptance.clientId"
            :options="subject.outstanding"
            option-label="name"
            option-value="clientId"
            :invalid="!!errors.clientId"
          />
          <small v-if="errors.clientId" class="error">{{ errors.clientId }}</small>
        </label>
        <label>
          Accepted on
          <InputText v-model="acceptance.acceptedOn" type="date" :invalid="!!errors.acceptedOn" />
          <small v-if="errors.acceptedOn" class="error">{{ errors.acceptedOn }}</small>
        </label>
        <label>
          How
          <Select
            v-model="acceptance.acceptanceMethod"
            :options="methodOptions"
            option-label="label"
            option-value="value"
          />
        </label>
        <label>
          Accepted by (if someone else acted for the client)
          <InputText v-model="acceptance.acceptedByName" maxlength="255" />
        </label>
        <label class="wide">
          Their authority to act
          <InputText v-model="acceptance.authorityNote" maxlength="1000" />
        </label>
        <label class="wide">
          Evidence (attach the signed copy after saving, or say where it is)
          <InputText v-model="acceptance.evidenceNote" maxlength="1000" />
        </label>
        <p class="wide hint small">
          Once a client has accepted, the engagement can no longer be edited.
        </p>
        <div class="wide row">
          <Button type="submit" label="Record acceptance" size="small" :loading="busy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="close" />
        </div>
      </form>

      <form v-if="mode === 'finish' && subject" class="grid" @submit.prevent="saveFinish">
        <label class="wide">
          Why {{ subject.title }} is ending
          <InputText v-model="reason" maxlength="1000" :invalid="!!errors.reason" />
          <small v-if="errors.reason" class="error">{{ errors.reason }}</small>
        </label>
        <div class="wide row">
          <Button type="submit" label="End engagement" size="small" :loading="busy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="close" />
        </div>
      </form>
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
.pre {
  white-space: pre-wrap;
  margin: 0.25rem 0;
}
.records {
  list-style: none;
  padding: 0;
  margin: 0;
  display: flex;
  flex-direction: column;
  gap: 1rem;
}
.row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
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
.error {
  color: var(--p-red-500);
}
</style>
