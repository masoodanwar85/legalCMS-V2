<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import AutoComplete, { type AutoCompleteCompleteEvent } from 'primevue/autocomplete'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import { listContacts, type ContactKind, type ContactSummary } from '../api'
import {
  AUTHORITY_TYPES,
  DOCUMENT_TYPES,
  VOI_METHODS,
  VOI_OUTCOMES,
  createAuthority,
  createVerification,
  deleteAuthority,
  labelOf,
  lastFour,
  listAuthorities,
  listVerifications,
  type Authority,
  type Verification,
} from '../intake'

/**
 * Identity checks and authorities to instruct, on a contact's page. It
 * records what the firm did; which standard applies is the firm's call, so
 * the standard is free text.
 */
const props = defineProps<{ contactId: number; kind: ContactKind }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('identity.manage'))

const verifications = ref<Verification[]>([])
const authorities = ref<Authority[]>([])
const failure = ref<string | null>(null)

const options = (values: readonly string[]) =>
  values.map((value) => ({ value, label: labelOf(value) }))
const methodOptions = options(VOI_METHODS)
const outcomeOptions = options(VOI_OUTCOMES)
const documentOptions = options(DOCUMENT_TYPES)
const authorityOptions = options(AUTHORITY_TYPES)

async function load() {
  failure.value = null
  try {
    ;[verifications.value, authorities.value] = await Promise.all([
      listVerifications(props.contactId),
      listAuthorities(props.contactId),
    ])
  } catch (e) {
    failure.value = messageOf(e)
  }
}

watch(() => props.contactId, load, { immediate: true })

// ---- recording a verification -------------------------------------------------------

const blankForm = () => ({
  verifiedOn: new Date().toISOString().slice(0, 10),
  method: 'in_person',
  outcome: 'verified',
  standard: '',
  provider: '',
  reviewOn: '',
  notes: '',
  documentType: '',
  issuer: '',
  documentNumber: '',
  expiresOn: '',
})
const form = ref(blankForm())
const showForm = ref(false)
const formError = ref<string | null>(null)

async function record() {
  formError.value = null
  const f = form.value
  try {
    await createVerification({
      contactId: props.contactId,
      verifiedOn: f.verifiedOn,
      verificationMethod: f.method,
      outcome: f.outcome,
      standard: f.standard,
      provider: f.provider,
      reviewOn: f.reviewOn,
      notes: f.notes,
      documents: f.documentType
        ? [
            {
              documentType: f.documentType,
              issuer: f.issuer,
              // Only the last four ever leave the browser.
              numberLast4: lastFour(f.documentNumber),
              expiresOn: f.expiresOn,
            },
          ]
        : [],
    })
    form.value = blankForm()
    showForm.value = false
    await load()
  } catch (e) {
    formError.value = messageOf(e)
  }
}

// ---- authorities ------------------------------------------------------------------------

const otherPick = ref<ContactSummary | null>(null)
const suggestions = ref<ContactSummary[]>([])
const authorityType = ref('director')
const evidence = ref('')
const authorityError = ref<string | null>(null)
const adding = ref(false)
function startAuthority() {
  otherPick.value = null
  evidence.value = ''
  authorityError.value = null
  adding.value = true
}

// An organisation names a person who may instruct for it; a person names
// an organisation they may instruct for.
const otherKind = computed<ContactKind>(() =>
  props.kind === 'organisation' ? 'individual' : 'organisation',
)

async function searchOther(event: AutoCompleteCompleteEvent) {
  try {
    const result = await listContacts(
      { q: event.query, kind: otherKind.value, status: 'active' },
      1,
      10,
    )
    suggestions.value = result.items
  } catch {
    suggestions.value = []
  }
}

async function addAuthority() {
  if (!otherPick.value || typeof otherPick.value !== 'object') return
  authorityError.value = null
  const other = otherPick.value.id
  try {
    await createAuthority({
      organisationContactId: props.kind === 'organisation' ? props.contactId : other,
      personContactId: props.kind === 'organisation' ? other : props.contactId,
      authorityType: authorityType.value,
      evidence: evidence.value,
    })
    adding.value = false
    await load()
  } catch (e) {
    authorityError.value = messageOf(e)
  }
}

async function removeAuthority(id: number) {
  try {
    await deleteAuthority(id)
    await load()
  } catch (e) {
    authorityError.value = messageOf(e)
  }
}
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Identity</span>
        <div v-if="canManage && !showForm" class="actions">
          <Button
            label="Record identity check"
            size="small"
            severity="secondary"
            outlined
            @click="showForm = true"
          />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error">{{ failure }}</Message>

      <form v-if="showForm" class="stack" @submit.prevent="record">
        <label>On <InputText v-model="form.verifiedOn" type="date" /></label>
        <label>
          How
          <Select
            v-model="form.method"
            :options="methodOptions"
            option-label="label"
            option-value="value"
          />
        </label>
        <label>
          Outcome
          <Select
            v-model="form.outcome"
            :options="outcomeOptions"
            option-label="label"
            option-value="value"
          />
        </label>
        <label>
          Standard followed
          <InputText v-model="form.standard" placeholder="e.g. ARNECC VOI Standard" />
        </label>
        <label
          >Provider <InputText v-model="form.provider" placeholder="If an identity agent did it"
        /></label>
        <label>
          Document
          <Select
            v-model="form.documentType"
            :options="documentOptions"
            option-label="label"
            option-value="value"
            show-clear
            placeholder="None"
          />
        </label>
        <template v-if="form.documentType">
          <label>Issuer <InputText v-model="form.issuer" /></label>
          <label>
            Document number
            <InputText v-model="form.documentNumber" autocomplete="off" />
            <small class="hint">Only the last four characters are kept.</small>
          </label>
          <label>Expires <InputText v-model="form.expiresOn" type="date" /></label>
        </template>
        <label>Review by <InputText v-model="form.reviewOn" type="date" /></label>
        <Message v-if="formError" severity="error">{{ formError }}</Message>
        <div class="row">
          <Button type="submit" label="Record" />
          <Button label="Cancel" text @click="showForm = false" />
        </div>
      </form>

      <ul class="list">
        <li v-for="v in verifications" :key="v.id">
          <Tag
            :value="labelOf(v.outcome)"
            :severity="
              v.outcome === 'verified' ? 'success' : v.outcome === 'referred' ? 'warn' : 'danger'
            "
          />
          {{ v.verifiedOn }}, {{ labelOf(v.method).toLowerCase() }}, by {{ v.verifiedBy }}
          <div v-if="v.standard" class="hint">Against: {{ v.standard }}</div>
          <div v-for="(d, i) in v.documents" :key="i" class="hint">
            {{ labelOf(d.documentType) }}<template v-if="d.issuer"> ({{ d.issuer }})</template
            ><template v-if="d.numberLast4"> ending {{ d.numberLast4 }}</template
            ><template v-if="d.expiresOn">, expires {{ d.expiresOn }}</template>
          </div>
          <div v-if="v.reviewOn" class="hint">Review by {{ v.reviewOn }}</div>
        </li>
        <li v-if="!verifications.length" class="hint">No identity check recorded.</li>
      </ul>

      <div class="card-head">
        <h4>{{ kind === 'organisation' ? 'Who may instruct' : 'May instruct for' }}</h4>
        <Button
          v-if="canManage && !adding"
          label="Add"
          size="small"
          text
          :aria-label="
            kind === 'organisation' ? 'Add who may instruct' : 'Add who they may instruct for'
          "
          @click="startAuthority"
        />
      </div>
      <ul class="list">
        <li v-for="a in authorities" :key="a.id">
          <RouterLink
            :to="{
              name: 'contact',
              params: { id: kind === 'organisation' ? a.personContactId : a.organisationContactId },
            }"
          >
            {{ kind === 'organisation' ? a.personName : a.organisationName }}
          </RouterLink>
          , {{ labelOf(a.authorityType).toLowerCase() }}
          <span v-if="a.evidence" class="hint">({{ a.evidence }})</span>
          <Button
            v-if="canManage"
            icon="pi pi-times"
            text
            size="small"
            severity="danger"
            aria-label="Remove authority"
            @click="removeAuthority(a.id)"
          />
        </li>
        <li v-if="!authorities.length" class="hint">None recorded.</li>
      </ul>
      <Message v-if="authorityError" severity="error">{{ authorityError }}</Message>
      <form v-if="adding" class="stack" @submit.prevent="addAuthority">
        <AutoComplete
          v-model="otherPick"
          :suggestions="suggestions"
          option-label="displayName"
          fluid
          :placeholder="kind === 'organisation' ? 'Find a person' : 'Find an organisation'"
          @complete="searchOther"
        />
        <Select
          v-model="authorityType"
          :options="authorityOptions"
          option-label="label"
          option-value="value"
        />
        <InputText v-model="evidence" placeholder="Evidence, e.g. ASIC extract" />
        <div class="row">
          <Button
            type="submit"
            label="Add"
            size="small"
            :disabled="!otherPick || typeof otherPick !== 'object'"
          />
          <Button label="Cancel" size="small" text severity="secondary" @click="adding = false" />
        </div>
      </form>
    </template>
  </Card>
</template>

<style scoped>
.list {
  list-style: none;
  padding: 0;
  margin: 0 0 0.75rem;
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
.hint {
  color: var(--p-text-muted-color);
  font-size: 0.875rem;
}
.stack {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  margin-bottom: 0.75rem;
}
.stack label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.row {
  display: flex;
  gap: 0.5rem;
}
h4 {
  margin: 1rem 0 0.5rem;
}
</style>
