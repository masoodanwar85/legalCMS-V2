<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import SelectButton from 'primevue/selectbutton'
import RadioButton from 'primevue/radiobutton'
import AutoComplete, { type AutoCompleteCompleteEvent } from 'primevue/autocomplete'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useToast } from 'primevue/usetoast'
import { useConfirm } from 'primevue/useconfirm'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import IdentityPanel from '../components/IdentityPanel.vue'
import {
  RELATIONSHIPS,
  createClient,
  createContact,
  createRelationship,
  deleteContact,
  deleteRelationship,
  describeRelationship,
  getContact,
  labelOfRelationship,
  listContacts,
  updateClient,
  updateContact,
  type Address,
  type Contact,
  type ContactInput,
  type ContactKind,
  type ContactSummary,
  type Email,
  type Individual,
  type Organisation,
  type Phone,
} from '../api'

/**
 * One contact: its details, lists, aliases, relationships and client record.
 * Without an id it creates a new contact, then moves to the new contact's page.
 */
const props = defineProps<{ id?: string }>()

const auth = useAuthStore()
const router = useRouter()
const toast = useToast()
const confirm = useConfirm()

const canManage = computed(() => auth.can('contacts.manage'))
const canDelete = computed(() => auth.can('contacts.delete'))
const canMerge = computed(() => auth.can('contacts.merge'))
const canManageClients = computed(() => auth.can('clients.manage'))
const canViewClients = computed(() => auth.can('clients.view'))
const canViewIdentity = computed(() => auth.can('identity.view'))

const contact = ref<Contact | null>(null)
const isNew = computed(() => !props.id)
const loading = ref(false)
const saving = ref(false)
const failure = ref<string | null>(null)
const formError = ref<string | null>(null)
const fieldErrors = ref<Record<string, string>>({})

// ---- form -----------------------------------------------------------------------

const kind = ref<ContactKind>('individual')
const kindOptions = [
  { label: 'Person', value: 'individual' },
  { label: 'Organisation', value: 'organisation' },
]

const blankIndividual = (): Individual => ({
  title: '',
  givenNames: '',
  middleNames: '',
  familyName: '',
  preferredName: '',
  dateOfBirth: '',
  dateOfDeath: '',
  occupation: '',
})
const blankOrganisation = (): Organisation => ({
  legalName: '',
  tradingName: '',
  organisationType: 'company',
  abn: '',
  acn: '',
})

const individual = reactive<Individual>(blankIndividual())
const organisation = reactive<Organisation>(blankOrganisation())
const addresses = ref<Address[]>([])
const emails = ref<Email[]>([])
const phones = ref<Phone[]>([])
const aliasesText = ref('')
const notes = ref('')
const status = ref<'active' | 'archived'>('active')

const individualFields: { key: keyof Individual; label: string; placeholder?: string }[] = [
  { key: 'title', label: 'Title' },
  { key: 'givenNames', label: 'Given names' },
  { key: 'middleNames', label: 'Middle names' },
  { key: 'familyName', label: 'Family name' },
  { key: 'preferredName', label: 'Known as' },
  { key: 'dateOfBirth', label: 'Date of birth', placeholder: 'yyyy-mm-dd' },
  { key: 'dateOfDeath', label: 'Date of death', placeholder: 'yyyy-mm-dd' },
  { key: 'occupation', label: 'Occupation' },
]
const organisationTypes = ['company', 'trust', 'partnership', 'association', 'government', 'other']
const addressKinds = ['postal', 'residential', 'business', 'other']
const emailKinds = ['work', 'personal', 'other']
const phoneKinds = ['mobile', 'work', 'home', 'fax', 'other']

function fill(record: Contact | null) {
  kind.value = record?.kind ?? 'individual'
  Object.assign(individual, blankIndividual(), record?.individual ?? {})
  Object.assign(organisation, blankOrganisation(), record?.organisation ?? {})
  addresses.value = (record?.addresses ?? []).map((a) => ({ ...a }))
  emails.value = (record?.emails ?? []).map((e) => ({ ...e }))
  phones.value = (record?.phones ?? []).map((p) => ({ ...p }))
  aliasesText.value = (record?.aliases ?? []).join('\n')
  notes.value = record?.notes ?? ''
  status.value = record?.status ?? 'active'
  formError.value = null
  fieldErrors.value = {}
}

async function load() {
  if (!props.id) {
    contact.value = null
    fill(null)
    return
  }
  loading.value = true
  failure.value = null
  try {
    contact.value = await getContact(Number(props.id))
    fill(contact.value)
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

watch(() => props.id, load, { immediate: true })

/** Mark one entry of a list as primary, and the others not. */
function makePrimary<T extends { isPrimary: boolean }>(list: T[], index: number) {
  list.forEach((entry, i) => (entry.isPrimary = i === index))
}

function input(): ContactInput {
  const body: ContactInput = {
    addresses: addresses.value,
    emails: emails.value,
    phones: phones.value,
    aliases: aliasesText.value
      .split('\n')
      .map((line) => line.trim())
      .filter((line) => line.length),
    notes: notes.value,
    status: status.value,
  }
  if (kind.value === 'individual') {
    body.individual = { ...individual }
  } else {
    body.organisation = { ...organisation }
  }
  return body
}

async function save() {
  saving.value = true
  formError.value = null
  fieldErrors.value = {}
  try {
    if (contact.value) {
      contact.value = await updateContact(contact.value.id, {
        ...input(),
        version: contact.value.version,
      })
      fill(contact.value)
      toast.add({
        severity: 'success',
        summary: 'Saved',
        detail: contact.value.displayName,
        life: 3000,
      })
    } else {
      const created = await createContact({ ...input(), kind: kind.value })
      toast.add({
        severity: 'success',
        summary: 'Contact created',
        detail: created.displayName,
        life: 3000,
      })
      await router.replace({ name: 'contact', params: { id: created.id } })
    }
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

function askDelete() {
  const current = contact.value
  if (!current) return
  confirm.require({
    header: 'Delete contact',
    message: `Delete “${current.displayName}”? Their details and relationships go too.`,
    icon: 'pi pi-exclamation-triangle',
    rejectProps: { label: 'Cancel', severity: 'secondary', text: true },
    acceptProps: { label: 'Delete', severity: 'danger' },
    accept: async () => {
      try {
        await deleteContact(current.id)
        toast.add({
          severity: 'success',
          summary: 'Deleted',
          detail: current.displayName,
          life: 3000,
        })
        await router.replace({ name: 'contacts' })
      } catch (e) {
        toast.add({ severity: 'error', summary: 'Not deleted', detail: messageOf(e), life: 6000 })
      }
    },
  })
}

// ---- client -------------------------------------------------------------------

const clientNumber = ref('')
const clientBusy = ref(false)

async function makeClient() {
  if (!contact.value) return
  clientBusy.value = true
  try {
    const created = await createClient({
      contactId: contact.value.id,
      clientNumber: clientNumber.value.trim() || undefined,
    })
    toast.add({
      severity: 'success',
      summary: 'Client opened',
      detail: created.clientNumber,
      life: 3000,
    })
    clientNumber.value = ''
    await load()
  } catch (e) {
    toast.add({ severity: 'error', summary: 'Not opened', detail: messageOf(e), life: 6000 })
  } finally {
    clientBusy.value = false
  }
}

async function setClientStatus(next: 'active' | 'former') {
  const id = contact.value?.client.id
  if (!id) return
  clientBusy.value = true
  try {
    await updateClient(id, { status: next })
    await load()
  } catch (e) {
    toast.add({ severity: 'error', summary: 'Not changed', detail: messageOf(e), life: 6000 })
  } finally {
    clientBusy.value = false
  }
}

// ---- relationships ------------------------------------------------------------

const relationshipOptions = RELATIONSHIPS.map((value) => ({
  value,
  label: labelOfRelationship(value),
}))
const relatedPick = ref<ContactSummary | null>(null)
const relatedSuggestions = ref<ContactSummary[]>([])
const relationship = ref<string>('spouse')
const relationshipDescription = ref('')
const relationshipError = ref<string | null>(null)

async function searchRelated(event: AutoCompleteCompleteEvent) {
  try {
    const result = await listContacts({ q: event.query, status: 'active' }, 1, 10)
    relatedSuggestions.value = result.items.filter((c) => c.id !== contact.value?.id)
  } catch {
    relatedSuggestions.value = []
  }
}

async function addRelationship() {
  if (!contact.value || !relatedPick.value || typeof relatedPick.value !== 'object') return
  relationshipError.value = null
  try {
    await createRelationship({
      contactId: contact.value.id,
      relatedContactId: relatedPick.value.id,
      relationship: relationship.value,
      description: relationshipDescription.value,
    })
    relatedPick.value = null
    relationshipDescription.value = ''
    await load()
  } catch (e) {
    relationshipError.value = messageOf(e)
  }
}

async function removeRelationship(id: number) {
  try {
    await deleteRelationship(id)
    await load()
  } catch (e) {
    toast.add({ severity: 'error', summary: 'Not removed', detail: messageOf(e), life: 6000 })
  }
}
</script>

<template>
  <div class="page">
    <header class="head">
      <div>
        <Button
          icon="pi pi-arrow-left"
          text
          aria-label="Back to contacts"
          @click="router.push({ name: 'contacts' })"
        />
        <h1>{{ contact ? contact.displayName : 'New contact' }}</h1>
        <Tag v-if="contact?.status === 'archived'" value="archived" severity="warn" />
      </div>
      <div class="actions">
        <Button
          v-if="contact && canMerge"
          label="Merge a duplicate"
          icon="pi pi-clone"
          severity="secondary"
          text
          @click="router.push({ name: 'contact-merge', query: { keep: contact.id } })"
        />
        <Button
          v-if="contact && canDelete"
          label="Delete"
          icon="pi pi-trash"
          severity="danger"
          text
          @click="askDelete"
        />
        <Button
          v-if="canManage"
          :label="isNew ? 'Create' : 'Save'"
          icon="pi pi-check"
          :loading="saving"
          @click="save"
        />
      </div>
    </header>

    <Message v-if="failure" severity="error">{{ failure }}</Message>
    <Message v-if="formError && !Object.keys(fieldErrors).length" severity="error">{{
      formError
    }}</Message>

    <div v-if="!failure && !loading" class="layout">
      <div class="main">
        <Card>
          <template #title>Details</template>
          <template #content>
            <SelectButton
              v-if="isNew"
              v-model="kind"
              :options="kindOptions"
              option-label="label"
              option-value="value"
              :allow-empty="false"
              class="kind"
            />

            <div v-if="kind === 'individual'" class="grid">
              <div v-for="field in individualFields" :key="field.key" class="field">
                <label :for="`ind-${field.key}`">{{ field.label }}</label>
                <InputText
                  :id="`ind-${field.key}`"
                  v-model="individual[field.key]"
                  :placeholder="field.placeholder"
                  :invalid="!!fieldErrors[field.key]"
                  :disabled="!canManage"
                />
                <small v-if="fieldErrors[field.key]" class="field-error">{{
                  fieldErrors[field.key]
                }}</small>
              </div>
            </div>

            <div v-else class="grid">
              <div class="field wide">
                <label for="org-legal">Legal name</label>
                <InputText
                  id="org-legal"
                  v-model="organisation.legalName"
                  :invalid="!!fieldErrors.legalName"
                  :disabled="!canManage"
                />
                <small v-if="fieldErrors.legalName" class="field-error">{{
                  fieldErrors.legalName
                }}</small>
              </div>
              <div class="field wide">
                <label for="org-trading">Trading name</label>
                <InputText
                  id="org-trading"
                  v-model="organisation.tradingName"
                  :disabled="!canManage"
                />
              </div>
              <div class="field">
                <label for="org-type">Type</label>
                <Select
                  v-model="organisation.organisationType"
                  input-id="org-type"
                  :options="organisationTypes"
                  :disabled="!canManage"
                />
              </div>
              <div class="field">
                <label for="org-abn">ABN</label>
                <InputText
                  id="org-abn"
                  v-model="organisation.abn"
                  :invalid="!!fieldErrors.abn"
                  :disabled="!canManage"
                />
                <small v-if="fieldErrors.abn" class="field-error">{{ fieldErrors.abn }}</small>
              </div>
              <div class="field">
                <label for="org-acn">ACN</label>
                <InputText
                  id="org-acn"
                  v-model="organisation.acn"
                  :invalid="!!fieldErrors.acn"
                  :disabled="!canManage"
                />
                <small v-if="fieldErrors.acn" class="field-error">{{ fieldErrors.acn }}</small>
              </div>
            </div>

            <div v-if="contact?.previousNames.length" class="previous">
              Formerly: {{ contact.previousNames.join(', ') }}
            </div>
            <div v-for="merged in contact?.mergedFrom" :key="merged.mergedAt" class="previous">
              Merged in: {{ merged.name
              }}<template v-if="merged.clientNumber"> (client {{ merged.clientNumber }})</template>,
              by {{ merged.mergedBy }} on
              {{ new Date(merged.mergedAt).toLocaleDateString('en-AU', { dateStyle: 'medium' }) }}
            </div>
          </template>
        </Card>

        <Card>
          <template #title>Addresses</template>
          <template #content>
            <small v-if="fieldErrors.addresses" class="field-error">{{
              fieldErrors.addresses
            }}</small>
            <div v-for="(address, i) in addresses" :key="i" class="entry">
              <Select
                v-model="address.kind"
                :options="addressKinds"
                aria-label="Address type"
                :disabled="!canManage"
              />
              <InputText
                v-model="address.line1"
                placeholder="Street"
                aria-label="Street"
                :disabled="!canManage"
              />
              <InputText
                v-model="address.line2"
                placeholder="Line 2"
                aria-label="Line 2"
                :disabled="!canManage"
              />
              <InputText
                v-model="address.suburb"
                placeholder="Suburb"
                aria-label="Suburb"
                :disabled="!canManage"
              />
              <InputText
                v-model="address.state"
                placeholder="State"
                aria-label="State"
                class="short"
                :disabled="!canManage"
              />
              <InputText
                v-model="address.postcode"
                placeholder="Postcode"
                aria-label="Postcode"
                class="short"
                :disabled="!canManage"
              />
              <InputText
                v-model="address.country"
                placeholder="Country"
                aria-label="Country"
                :disabled="!canManage"
              />
              <span class="primary">
                <RadioButton
                  :model-value="address.isPrimary"
                  :value="true"
                  :input-id="`addr-primary-${i}`"
                  :disabled="!canManage"
                  @update:model-value="makePrimary(addresses, i)"
                />
                <label :for="`addr-primary-${i}`">Primary</label>
              </span>
              <Button
                v-if="canManage"
                icon="pi pi-times"
                text
                rounded
                severity="danger"
                aria-label="Remove address"
                @click="addresses.splice(i, 1)"
              />
            </div>
            <Button
              v-if="canManage"
              label="Add address"
              icon="pi pi-plus"
              text
              size="small"
              @click="
                addresses.push({
                  kind: 'postal',
                  line1: '',
                  line2: '',
                  suburb: '',
                  state: '',
                  postcode: '',
                  country: 'Australia',
                  isPrimary: !addresses.length,
                })
              "
            />
          </template>
        </Card>

        <Card>
          <template #title>Email and phone</template>
          <template #content>
            <small v-if="fieldErrors.emails" class="field-error">{{ fieldErrors.emails }}</small>
            <div v-for="(email, i) in emails" :key="`e${i}`" class="entry">
              <Select
                v-model="email.kind"
                :options="emailKinds"
                aria-label="Email type"
                :disabled="!canManage"
              />
              <InputText
                v-model="email.email"
                type="email"
                placeholder="Email"
                aria-label="Email"
                :disabled="!canManage"
              />
              <span class="primary">
                <RadioButton
                  :model-value="email.isPrimary"
                  :value="true"
                  :input-id="`email-primary-${i}`"
                  :disabled="!canManage"
                  @update:model-value="makePrimary(emails, i)"
                />
                <label :for="`email-primary-${i}`">Primary</label>
              </span>
              <Button
                v-if="canManage"
                icon="pi pi-times"
                text
                rounded
                severity="danger"
                aria-label="Remove email"
                @click="emails.splice(i, 1)"
              />
            </div>
            <Button
              v-if="canManage"
              label="Add email"
              icon="pi pi-plus"
              text
              size="small"
              @click="emails.push({ kind: 'work', email: '', isPrimary: !emails.length })"
            />

            <small v-if="fieldErrors.phones" class="field-error">{{ fieldErrors.phones }}</small>
            <div v-for="(phone, i) in phones" :key="`p${i}`" class="entry">
              <Select
                v-model="phone.kind"
                :options="phoneKinds"
                aria-label="Phone type"
                :disabled="!canManage"
              />
              <InputText
                v-model="phone.number"
                placeholder="Number"
                aria-label="Phone number"
                :disabled="!canManage"
              />
              <span class="primary">
                <RadioButton
                  :model-value="phone.isPrimary"
                  :value="true"
                  :input-id="`phone-primary-${i}`"
                  :disabled="!canManage"
                  @update:model-value="makePrimary(phones, i)"
                />
                <label :for="`phone-primary-${i}`">Primary</label>
              </span>
              <Button
                v-if="canManage"
                icon="pi pi-times"
                text
                rounded
                severity="danger"
                aria-label="Remove phone"
                @click="phones.splice(i, 1)"
              />
            </div>
            <Button
              v-if="canManage"
              label="Add phone"
              icon="pi pi-plus"
              text
              size="small"
              @click="phones.push({ kind: 'mobile', number: '', isPrimary: !phones.length })"
            />
          </template>
        </Card>

        <Card>
          <template #title>Other</template>
          <template #content>
            <div class="field">
              <label for="c-aliases">Also known as (one per line)</label>
              <Textarea
                id="c-aliases"
                v-model="aliasesText"
                rows="2"
                auto-resize
                :invalid="!!fieldErrors.aliases"
                :disabled="!canManage"
              />
              <small v-if="fieldErrors.aliases" class="field-error">{{
                fieldErrors.aliases
              }}</small>
            </div>
            <div class="field">
              <label for="c-notes">Notes</label>
              <Textarea id="c-notes" v-model="notes" rows="3" auto-resize :disabled="!canManage" />
            </div>
            <div v-if="!isNew" class="field">
              <label for="c-status">Status</label>
              <Select
                v-model="status"
                input-id="c-status"
                :options="['active', 'archived']"
                :disabled="!canManage"
              />
            </div>
          </template>
        </Card>
      </div>

      <aside v-if="contact" class="side">
        <Card v-if="canViewClients">
          <template #title>Client</template>
          <template #content>
            <div v-if="contact.client.id">
              <p>
                <strong>{{ contact.client.clientNumber }}</strong>
                <Tag
                  :value="contact.client.status"
                  :severity="contact.client.status === 'active' ? 'success' : 'secondary'"
                />
              </p>
              <Button
                v-if="canManageClients && contact.client.status === 'active'"
                label="Mark former client"
                severity="secondary"
                size="small"
                :loading="clientBusy"
                @click="setClientStatus('former')"
              />
              <Button
                v-if="canManageClients && contact.client.status === 'former'"
                label="Act for them again"
                severity="secondary"
                size="small"
                :loading="clientBusy"
                @click="setClientStatus('active')"
              />
            </div>
            <div v-else-if="canManageClients" class="field">
              <p class="hint">Not a client.</p>
              <label for="c-number">Client number (leave blank to issue the next one)</label>
              <InputText id="c-number" v-model="clientNumber" />
              <Button
                label="Make client"
                icon="pi pi-briefcase"
                size="small"
                :loading="clientBusy"
                :disabled="contact.status === 'archived'"
                @click="makeClient"
              />
            </div>
            <p v-else class="hint">Not a client.</p>
          </template>
        </Card>

        <Card>
          <template #title>Relationships</template>
          <template #content>
            <ul class="relationships">
              <li v-for="rel in contact.relationships" :key="rel.id">
                <RouterLink
                  :to="{
                    name: 'contact',
                    params: {
                      id: rel.contactId === contact.id ? rel.relatedContactId : rel.contactId,
                    },
                  }"
                  >{{ describeRelationship(rel, contact.id) }}</RouterLink
                >
                <Button
                  v-if="canManage"
                  icon="pi pi-times"
                  text
                  rounded
                  size="small"
                  severity="danger"
                  aria-label="Remove relationship"
                  @click="removeRelationship(rel.id)"
                />
              </li>
              <li v-if="!contact.relationships.length" class="hint">None recorded.</li>
            </ul>

            <form v-if="canManage" class="field" @submit.prevent="addRelationship">
              <label for="rel-kind">{{ contact.displayName }} is</label>
              <Select
                v-model="relationship"
                input-id="rel-kind"
                :options="relationshipOptions"
                option-label="label"
                option-value="value"
              />
              <InputText
                v-if="relationship === 'other'"
                v-model="relationshipDescription"
                placeholder="Describe it"
                aria-label="Description"
              />
              <label for="rel-contact">of</label>
              <AutoComplete
                v-model="relatedPick"
                input-id="rel-contact"
                :suggestions="relatedSuggestions"
                option-label="displayName"
                placeholder="Search contacts"
                @complete="searchRelated"
              />
              <Message v-if="relationshipError" severity="error">{{ relationshipError }}</Message>
              <Button
                type="submit"
                label="Add relationship"
                size="small"
                :disabled="!relatedPick"
              />
            </form>
          </template>
        </Card>

        <IdentityPanel v-if="canViewIdentity" :contact-id="contact.id" :kind="contact.kind" />
      </aside>
    </div>
  </div>
</template>

<style scoped>
.head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 1rem;
}
.head > div {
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
  align-items: start;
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
.kind {
  margin-bottom: 1rem;
}
.grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(14rem, 1fr));
  gap: 0.75rem;
}
.field {
  display: flex;
  flex-direction: column;
  gap: 0.35rem;
  margin-bottom: 0.5rem;
}
.field.wide {
  grid-column: span 2;
}
.field label {
  font-weight: 500;
}
.entry {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  align-items: center;
  margin-bottom: 0.5rem;
}
.entry .short {
  width: 6rem;
}
.primary {
  display: inline-flex;
  align-items: center;
  gap: 0.25rem;
}
.previous,
.hint {
  color: var(--p-text-muted-color);
}
.field-error {
  color: var(--p-red-500);
}
.relationships {
  list-style: none;
  padding: 0;
  margin: 0 0 1rem;
}
.relationships li {
  display: flex;
  justify-content: space-between;
  align-items: center;
}
@media (max-width: 900px) {
  .layout {
    grid-template-columns: 1fr;
  }
}
</style>
