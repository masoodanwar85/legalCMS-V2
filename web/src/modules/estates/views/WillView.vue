<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import Button from 'primevue/button'
import Card from 'primevue/card'
import Dialog from 'primevue/dialog'
import InputNumber from 'primevue/inputnumber'
import InputText from 'primevue/inputtext'
import Message from 'primevue/message'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Textarea from 'primevue/textarea'
import { useToast } from 'primevue/usetoast'
import { useAuthStore } from '@/stores/auth'
import { api } from '@/api/client'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import { labelOf } from '@/modules/billing/api'
import { sydneyToday } from '@/modules/trust/api'
import { listDocuments, type GenerateFormInput, type LegalDocument } from '@/modules/documents/api'
import GenerateForm from '@/modules/documents/components/GenerateForm.vue'
import FormDialog from '../components/FormDialog.vue'
import PickInput from '../components/PickInput.vue'
import { choicesOf, searchContacts, type FormSpec, type Picked } from '../forms'
import {
  APPOINTMENT_ROLES,
  GIFT_KINDS,
  commandWill,
  generateWill,
  getWill,
  residueTotal,
  updateWill,
  type Will,
  type WillCommand,
} from '../api'

/**
 * One will: who is appointed, the gifts, and who shares what is left. Only
 * a draft can be changed, and it is saved whole. The person's name in each
 * row is a contact or typed text.
 */
const props = defineProps<{ id: string }>()

const auth = useAuthStore()
const toast = useToast()
const canManage = computed(() => auth.can('estates.manage'))
const canApprove = computed(() => auth.can('estates.approve'))

const will = ref<Will | null>(null)
const failure = ref<string | null>(null)
const errors = ref<Record<string, string>>({})
const saving = ref(false)
const command = ref<FormSpec | null>(null)
const editable = computed(() => canManage.value && will.value?.status === 'draft')

interface Row {
  key: number
  who: Picked
}
interface AppointmentRow extends Row {
  role: string
  note: string
}
interface GiftRow extends Row {
  kind: string
  description: string
  amount: string
  conditionText: string
  ifFails: string
}
interface ShareRow extends Row {
  shareNumerator: number | null
  shareDenominator: number | null
  conditionText: string
  ifFails: string
}
const form = reactive({
  testatorName: '',
  background: '',
  funeralWishes: '',
  otherWishes: '',
  appointments: [] as AppointmentRow[],
  gifts: [] as GiftRow[],
  residue: [] as ShareRow[],
})

let keys = 0
const newKey = () => ++keys
const who = (contactId: number | '', name: string): Picked =>
  contactId ? { label: name, value: contactId } : name

/** The form as it would be sent, and as it was last loaded: they differ when something is unsaved. */
const sent = computed(() => {
  const person = (picked: Picked, nameKey: 'personName' | 'recipientName') =>
    picked !== null && typeof picked === 'object'
      ? { contactId: Number(picked.value), [nameKey]: picked.label }
      : { contactId: 0, [nameKey]: picked ?? '' }
  return {
    testatorName: form.testatorName,
    background: form.background,
    funeralWishes: form.funeralWishes,
    otherWishes: form.otherWishes,
    appointments: form.appointments.map(({ role, note, who }) => ({
      role,
      note,
      ...person(who, 'personName'),
    })),
    gifts: form.gifts.map(({ kind, description, amount, conditionText, ifFails, who }) => ({
      kind,
      description,
      amount,
      conditionText,
      ifFails,
      ...person(who, 'recipientName'),
    })),
    residue: form.residue.map(
      ({ shareNumerator, shareDenominator, conditionText, ifFails, who }) => ({
        shareNumerator,
        shareDenominator,
        conditionText,
        ifFails,
        ...person(who, 'recipientName'),
      }),
    ),
  }
})
const loaded = ref('')
const unsaved = computed(() => editable.value && JSON.stringify(sent.value) !== loaded.value)
const total = computed(() => residueTotal(form.residue))

function show(found: Will) {
  will.value = found
  Object.assign(form, {
    testatorName: found.testatorName,
    background: found.background,
    funeralWishes: found.funeralWishes,
    otherWishes: found.otherWishes,
    appointments: found.appointments.map(({ role, note, contactId, personName }) => ({
      key: newKey(),
      role,
      note,
      who: who(contactId, personName),
    })),
    gifts: found.gifts.map((g) => ({
      key: newKey(),
      kind: g.kind,
      description: g.description,
      amount: g.amount,
      conditionText: g.conditionText,
      ifFails: g.ifFails,
      who: who(g.contactId, g.recipientName),
    })),
    residue: found.residue.map((r) => ({
      key: newKey(),
      shareNumerator: r.shareNumerator,
      shareDenominator: r.shareDenominator,
      conditionText: r.conditionText,
      ifFails: r.ifFails,
      who: who(r.contactId, r.recipientName),
    })),
  })
  loaded.value = JSON.stringify(sent.value)
}

async function load() {
  const id = Number(props.id)
  try {
    const found = await getWill(id)
    if (id === Number(props.id)) show(found)
  } catch (e) {
    failure.value = messageOf(e)
  }
}
watch(
  () => props.id,
  () => {
    will.value = null
    failure.value = null
    load()
  },
  { immediate: true },
)

async function save() {
  if (!will.value) return
  saving.value = true
  errors.value = {}
  failure.value = null
  try {
    show(
      await updateWill(will.value.id, {
        ...(sent.value as unknown as Partial<Will>),
        version: will.value.version,
      }),
    )
    toast.add({ severity: 'success', summary: 'Saved', life: 2500 })
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    // What was typed stays: reloading would lose it.
    failure.value = isStale(e)
      ? 'Someone else changed this will. Copy what you typed, then reload the page.'
      : messageOf(e)
  } finally {
    saving.value = false
  }
}

const addAppointment = () =>
  form.appointments.push({ key: newKey(), role: 'executor', who: '', note: '' })
const addGift = () =>
  form.gifts.push({
    key: newKey(),
    kind: 'money',
    description: '',
    amount: '',
    conditionText: '',
    ifFails: '',
    who: '',
  })
const addShare = () =>
  form.residue.push({
    key: newKey(),
    shareNumerator: 1,
    shareDenominator: form.residue.length + 1,
    conditionText: '',
    ifFails: '',
    who: '',
  })

/** Link the exact signed copy: usually a scan uploaded to the matter after signing. */
async function openOriginal() {
  const now = will.value
  if (!now) return
  try {
    const found = await listDocuments(now.matterId)
    command.value = {
      title: 'Link the signed copy',
      intro:
        'Upload the signed will to the matter first. Its latest version is linked, and a later version does not move the link.',
      fields: [
        {
          name: 'documentId',
          label: 'Document',
          kind: 'choice',
          choices: found.map((d) => ({ label: d.title, value: d.id })),
        },
      ],
      submitLabel: 'Link',
      save: (input) => api.post(`/wills/${now.id}/original`, { ...input, version: now.version }),
    }
  } catch (e) {
    failure.value = messageOf(e)
  }
}

/** The steps after drafting. Each is a short form. */
function open(step: WillCommand) {
  const now = will.value
  if (!now) return
  const run = (input: Record<string, unknown>) =>
    commandWill(now.id, step, { ...input, version: now.version })
  const open: Record<WillCommand, FormSpec> = {
    approve: {
      title: 'Approve for signing',
      intro: 'Its text cannot be changed after this, unless it is taken back to draft.',
      fields: [
        {
          name: 'note',
          label: 'Note',
          kind: 'long',
          hint: now.issues.length ? 'Say why the points listed are all right.' : undefined,
        },
      ],
      submitLabel: 'Approve',
      save: run,
    },
    redraft: {
      title: 'Back to draft',
      intro: 'The approval is dropped, and it has to be approved again.',
      fields: [],
      submitLabel: 'Back to draft',
      save: run,
    },
    sign: {
      title: 'Record the signing',
      intro:
        'This records what happened. Whether it was signed and witnessed properly is for the lawyer to judge.',
      fields: [
        { name: 'signedOn', label: 'Signed on', kind: 'day' },
        { name: 'signedAtPlace', label: 'Where' },
        { name: 'witnessNames', label: 'Witnesses' },
        { name: 'signingNote', label: 'Note', kind: 'long' },
      ],
      values: { signedOn: sydneyToday() },
      submitLabel: 'Record',
      save: run,
    },
    retire: {
      title: 'Retire this will',
      intro: 'For one that no longer counts. It stays on the record and cannot be brought back.',
      fields: [
        { name: 'retiredOn', label: 'From', kind: 'day' },
        {
          name: 'reason',
          label: 'Why',
          kind: 'long',
          hint: 'For example: replaced by a new will.',
        },
      ],
      values: { retiredOn: sydneyToday() },
      submitLabel: 'Retire',
      danger: true,
      save: run,
    },
  }
  command.value = open[step]
}

// ---- the document --------------------------------------------------------------------

const generating = ref(false)
const documents = ref<LegalDocument[]>([])
const canGenerate = computed(
  () => auth.can('documents.manage') && ['draft', 'approved'].includes(will.value?.status ?? ''),
)
async function startGenerate() {
  if (!will.value) return
  try {
    documents.value = auth.can('documents.view') ? await listDocuments(will.value.matterId) : []
    generating.value = true
  } catch (e) {
    failure.value = messageOf(e)
  }
}
const generate = (templateId: number, input: GenerateFormInput) =>
  generateWill(will.value!.id, templateId, { ...input, version: will.value!.version })

async function stale() {
  generating.value = false
  await load()
  failure.value = 'Someone else changed this will. It has been reloaded; try again.'
}
</script>

<template>
  <div class="page">
    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

    <template v-if="will">
      <header class="head">
        <h1>{{ labelOf(will.kind) }} of {{ will.testatorName }}</h1>
        <Tag
          :value="labelOf(will.status)"
          :severity="will.status === 'signed' ? 'success' : 'secondary'"
        />
        <RouterLink :to="{ name: 'matter', params: { id: will.matterId } }">The matter</RouterLink>
      </header>

      <div class="hint">
        <p v-if="will.approvedByName">
          Approved by {{ will.approvedByName }}. {{ will.approvalNote }}
        </p>
        <p v-if="will.signedOn">
          Signed {{ will.signedOn }} {{ will.signedAtPlace }}
          <template v-if="will.witnessNames">Witnesses: {{ will.witnessNames }}.</template>
          {{ will.signingNote }}
        </p>
        <p v-if="'documentId' in will.signedDocument">
          Signed copy:
          <RouterLink :to="{ name: 'document', params: { id: will.signedDocument.documentId } }"
            >{{ will.signedDocument.title || 'the document' }}, version
            {{ will.signedDocument.versionNumber }}</RouterLink
          >
        </p>
        <p v-if="will.retiredOn">Retired {{ will.retiredOn }}: {{ will.retiredReason }}</p>
      </div>

      <Message
        v-for="(issue, i) in will.issues"
        :key="i"
        :severity="issue.blocking ? 'warn' : 'info'"
      >
        {{ issue.message }}
        {{ issue.blocking ? 'Fix this before it is approved.' : 'Approving it needs a note.' }}
      </Message>

      <div class="row">
        <template v-if="will.status === 'draft' && canApprove">
          <Button
            label="Approve"
            :disabled="unsaved || will.issues.some((i) => i.blocking)"
            @click="open('approve')"
          />
        </template>
        <Button
          v-if="canGenerate"
          label="Generate document"
          icon="pi pi-file-edit"
          severity="secondary"
          :disabled="unsaved"
          @click="startGenerate"
        />
        <small v-if="unsaved" class="hint">Save your changes first.</small>
        <template v-if="canManage">
          <Button v-if="will.status === 'approved'" label="Record signing" @click="open('sign')" />
          <Button
            v-if="will.status === 'approved'"
            label="Back to draft"
            severity="secondary"
            @click="open('redraft')"
          />
          <Button
            v-if="['signed', 'retired'].includes(will.status) && auth.can('documents.view')"
            :label="
              'documentId' in will.signedDocument
                ? 'Change the signed copy'
                : 'Link the signed copy'
            "
            severity="secondary"
            @click="openOriginal"
          />
          <Button
            v-if="will.status !== 'retired'"
            label="Retire"
            text
            severity="secondary"
            @click="open('retire')"
          />
        </template>
      </div>

      <form class="stack" @submit.prevent="save">
        <Card>
          <template #title>Instructions</template>
          <template #content>
            <div class="stack">
              <label>
                Full name as it should read
                <InputText
                  v-model="form.testatorName"
                  :disabled="!editable"
                  :invalid="!!errors.testatorName"
                />
              </label>
              <label>
                Family, assets and other background
                <Textarea v-model="form.background" rows="3" auto-resize :disabled="!editable" />
              </label>
              <label>
                Funeral wishes
                <Textarea v-model="form.funeralWishes" rows="2" auto-resize :disabled="!editable" />
              </label>
              <label>
                Other wishes
                <Textarea v-model="form.otherWishes" rows="2" auto-resize :disabled="!editable" />
              </label>
            </div>
          </template>
        </Card>

        <Card>
          <template #title>Executors and other appointments</template>
          <template #content>
            <small v-if="errors.appointments" class="error">{{ errors.appointments }}</small>
            <p v-if="!form.appointments.length" class="hint">Nobody is appointed.</p>
            <div v-for="(row, i) in form.appointments" :key="row.key" class="line">
              <label>
                As
                <Select
                  v-model="row.role"
                  :options="choicesOf(APPOINTMENT_ROLES)"
                  option-label="label"
                  option-value="value"
                  :disabled="!editable"
                />
              </label>
              <label>
                Who
                <PickInput v-model="row.who" :search="searchContacts" :disabled="!editable" />
              </label>
              <label class="grow">
                Note
                <InputText v-model="row.note" :disabled="!editable" />
              </label>
              <Button
                v-if="editable"
                icon="pi pi-trash"
                text
                severity="secondary"
                :aria-label="`Remove appointment ${i + 1}`"
                @click="form.appointments.splice(i, 1)"
              />
            </div>
            <Button
              v-if="editable"
              label="Add a person"
              icon="pi pi-plus"
              text
              @click="addAppointment"
            />
          </template>
        </Card>

        <Card>
          <template #title>Gifts</template>
          <template #content>
            <small v-if="errors.gifts" class="error">{{ errors.gifts }}</small>
            <p v-if="!form.gifts.length" class="hint">No gifts.</p>
            <div v-for="(row, i) in form.gifts" :key="row.key" class="line">
              <label>
                Kind
                <Select
                  v-model="row.kind"
                  :options="choicesOf(GIFT_KINDS)"
                  option-label="label"
                  option-value="value"
                  :disabled="!editable"
                />
              </label>
              <label>
                To
                <PickInput v-model="row.who" :search="searchContacts" :disabled="!editable" />
              </label>
              <label>
                Amount
                <InputText v-model="row.amount" inputmode="decimal" :disabled="!editable" />
              </label>
              <label class="grow">
                What
                <InputText v-model="row.description" :disabled="!editable" />
              </label>
              <label class="grow">
                Only if
                <InputText v-model="row.conditionText" :disabled="!editable" />
              </label>
              <label class="grow">
                If not, then
                <InputText v-model="row.ifFails" :disabled="!editable" />
              </label>
              <Button
                v-if="editable"
                icon="pi pi-trash"
                text
                severity="secondary"
                :aria-label="`Remove gift ${i + 1}`"
                @click="form.gifts.splice(i, 1)"
              />
            </div>
            <Button v-if="editable" label="Add a gift" icon="pi pi-plus" text @click="addGift" />
          </template>
        </Card>

        <Card>
          <template #title>Who shares what is left</template>
          <template #content>
            <p class="hint">
              Give each share as a fraction, such as 1 of 3. Together they must make exactly one
              whole.
            </p>
            <small v-if="errors.residue" class="error">{{ errors.residue }}</small>
            <div v-for="(row, i) in form.residue" :key="row.key" class="line">
              <label>
                To
                <PickInput v-model="row.who" :search="searchContacts" :disabled="!editable" />
              </label>
              <label class="part">
                Share
                <InputNumber
                  v-model="row.shareNumerator"
                  :min="1"
                  :use-grouping="false"
                  fluid
                  :disabled="!editable"
                />
              </label>
              <label class="part">
                of
                <InputNumber
                  v-model="row.shareDenominator"
                  :min="1"
                  :use-grouping="false"
                  fluid
                  :disabled="!editable"
                />
              </label>
              <label class="grow">
                Only if
                <InputText v-model="row.conditionText" :disabled="!editable" />
              </label>
              <label class="grow">
                If not, then
                <InputText v-model="row.ifFails" :disabled="!editable" />
              </label>
              <Button
                v-if="editable"
                icon="pi pi-trash"
                text
                severity="secondary"
                :aria-label="`Remove share ${i + 1}`"
                @click="form.residue.splice(i, 1)"
              />
            </div>
            <p v-if="form.residue.length" :class="total === '1' ? 'hint' : 'error'">
              {{
                total === '1'
                  ? 'The shares make the whole.'
                  : total
                    ? `The shares make ${total}, not the whole.`
                    : 'A share is not filled in.'
              }}
            </p>
            <Button v-if="editable" label="Add a share" icon="pi pi-plus" text @click="addShare" />
          </template>
        </Card>

        <div v-if="editable">
          <Button type="submit" label="Save" :loading="saving" :disabled="!unsaved" />
        </div>
      </form>
    </template>

    <Dialog
      v-model:visible="generating"
      modal
      header="Generate document"
      :style="{ width: 'min(36rem, 95vw)' }"
    >
      <GenerateForm
        v-if="will"
        source="will"
        :title="`${labelOf(will.kind)} of ${will.testatorName}`"
        :documents="documents"
        :generate="generate"
        @cancel="generating = false"
        @stale="stale"
      />
    </Dialog>
    <FormDialog v-model="command" @done="load" @stale="stale" />
  </div>
</template>

<style scoped>
.page,
.stack {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}
.head {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.75rem;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
}
label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.line {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-end;
  gap: 0.75rem;
  padding: 0.5rem 0;
  border-bottom: 1px solid var(--p-content-border-color);
}
.grow {
  flex: 1 1 12rem;
}
.part {
  width: 5rem;
}
.hint {
  color: var(--p-text-muted-color);
}
.hint p {
  margin: 0;
}
.error {
  color: var(--p-red-500);
}
</style>
