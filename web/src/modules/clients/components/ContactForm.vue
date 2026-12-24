<script setup lang="ts">
import { reactive, ref } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import SelectButton from 'primevue/selectbutton'
import RadioButton from 'primevue/radiobutton'
import Message from 'primevue/message'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import {
  INDIVIDUAL_FIELDS as individualFields,
  createContact,
  updateContact,
  type Address,
  type Contact,
  type ContactInput,
  type ContactKind,
  type Email,
  type Individual,
  type Organisation,
  type Phone,
} from '../api'

/**
 * The form for a new contact, or for changing one. It starts from the contact
 * as it was when the form opened, so what is typed survives the page being read
 * again behind it.
 */
const props = defineProps<{ contact: Contact | null }>()
const emit = defineEmits<{ saved: [contact: Contact]; stale: [message: string]; cancel: [] }>()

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

const record = props.contact
const kind = ref<ContactKind>(record?.kind ?? 'individual')
const individual = reactive<Individual>({ ...blankIndividual(), ...record?.individual })
const organisation = reactive<Organisation>({ ...blankOrganisation(), ...record?.organisation })
const addresses = ref<Address[]>((record?.addresses ?? []).map((a) => ({ ...a })))
const emails = ref<Email[]>((record?.emails ?? []).map((e) => ({ ...e })))
const phones = ref<Phone[]>((record?.phones ?? []).map((p) => ({ ...p })))
const aliasesText = ref((record?.aliases ?? []).join('\n'))
const notes = ref(record?.notes ?? '')
const status = ref<'active' | 'archived'>(record?.status ?? 'active')

const organisationTypes = ['company', 'trust', 'partnership', 'association', 'government', 'other']
const addressKinds = ['postal', 'residential', 'business', 'other']
const emailKinds = ['work', 'personal', 'other']
const phoneKinds = ['mobile', 'work', 'home', 'fax', 'other']

const saving = ref(false)
const formError = ref<string | null>(null)
const fieldErrors = ref<Record<string, string>>({})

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
    emit(
      'saved',
      record
        ? await updateContact(record.id, { ...input(), version: record.version })
        : await createContact({ ...input(), kind: kind.value }),
    )
  } catch (e) {
    if (isStale(e)) {
      emit('stale', messageOf(e))
      return
    }
    formError.value = messageOf(e)
    fieldErrors.value = fieldErrorsOf(e)
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <Card>
    <template #content>
      <form @submit.prevent="save">
        <section>
          <h2>Details</h2>
          <SelectButton
            v-if="!contact"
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
              />
              <small v-if="fieldErrors.legalName" class="field-error">{{
                fieldErrors.legalName
              }}</small>
            </div>
            <div class="field wide">
              <label for="org-trading">Trading name</label>
              <InputText id="org-trading" v-model="organisation.tradingName" />
            </div>
            <div class="field">
              <label for="org-type">Type</label>
              <Select
                v-model="organisation.organisationType"
                input-id="org-type"
                :options="organisationTypes"
              />
            </div>
            <div class="field">
              <label for="org-abn">ABN</label>
              <InputText id="org-abn" v-model="organisation.abn" :invalid="!!fieldErrors.abn" />
              <small v-if="fieldErrors.abn" class="field-error">{{ fieldErrors.abn }}</small>
            </div>
            <div class="field">
              <label for="org-acn">ACN</label>
              <InputText id="org-acn" v-model="organisation.acn" :invalid="!!fieldErrors.acn" />
              <small v-if="fieldErrors.acn" class="field-error">{{ fieldErrors.acn }}</small>
            </div>
          </div>
        </section>

        <section>
          <h2>Addresses</h2>
          <small v-if="fieldErrors.addresses" class="field-error">{{
            fieldErrors.addresses
          }}</small>
          <div v-for="(address, i) in addresses" :key="i" class="entry">
            <Select v-model="address.kind" :options="addressKinds" aria-label="Address type" />
            <InputText v-model="address.line1" placeholder="Street" aria-label="Street" />
            <InputText v-model="address.line2" placeholder="Line 2" aria-label="Line 2" />
            <InputText v-model="address.suburb" placeholder="Suburb" aria-label="Suburb" />
            <InputText
              v-model="address.state"
              placeholder="State"
              aria-label="State"
              class="short"
            />
            <InputText
              v-model="address.postcode"
              placeholder="Postcode"
              aria-label="Postcode"
              class="short"
            />
            <InputText v-model="address.country" placeholder="Country" aria-label="Country" />
            <span class="primary">
              <RadioButton
                :model-value="address.isPrimary"
                :value="true"
                :input-id="`addr-primary-${i}`"
                @update:model-value="makePrimary(addresses, i)"
              />
              <label :for="`addr-primary-${i}`">Primary</label>
            </span>
            <Button
              icon="pi pi-times"
              text
              rounded
              severity="danger"
              aria-label="Remove address"
              @click="addresses.splice(i, 1)"
            />
          </div>
          <Button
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
        </section>

        <section>
          <h2>Email and phone</h2>
          <small v-if="fieldErrors.emails" class="field-error">{{ fieldErrors.emails }}</small>
          <div v-for="(email, i) in emails" :key="`e${i}`" class="entry">
            <Select v-model="email.kind" :options="emailKinds" aria-label="Email type" />
            <InputText v-model="email.email" type="email" placeholder="Email" aria-label="Email" />
            <span class="primary">
              <RadioButton
                :model-value="email.isPrimary"
                :value="true"
                :input-id="`email-primary-${i}`"
                @update:model-value="makePrimary(emails, i)"
              />
              <label :for="`email-primary-${i}`">Primary</label>
            </span>
            <Button
              icon="pi pi-times"
              text
              rounded
              severity="danger"
              aria-label="Remove email"
              @click="emails.splice(i, 1)"
            />
          </div>
          <Button
            label="Add email"
            icon="pi pi-plus"
            text
            size="small"
            @click="emails.push({ kind: 'work', email: '', isPrimary: !emails.length })"
          />

          <small v-if="fieldErrors.phones" class="field-error">{{ fieldErrors.phones }}</small>
          <div v-for="(phone, i) in phones" :key="`p${i}`" class="entry">
            <Select v-model="phone.kind" :options="phoneKinds" aria-label="Phone type" />
            <InputText v-model="phone.number" placeholder="Number" aria-label="Phone number" />
            <span class="primary">
              <RadioButton
                :model-value="phone.isPrimary"
                :value="true"
                :input-id="`phone-primary-${i}`"
                @update:model-value="makePrimary(phones, i)"
              />
              <label :for="`phone-primary-${i}`">Primary</label>
            </span>
            <Button
              icon="pi pi-times"
              text
              rounded
              severity="danger"
              aria-label="Remove phone"
              @click="phones.splice(i, 1)"
            />
          </div>
          <Button
            label="Add phone"
            icon="pi pi-plus"
            text
            size="small"
            @click="phones.push({ kind: 'mobile', number: '', isPrimary: !phones.length })"
          />
        </section>

        <section>
          <h2>Other</h2>
          <div class="field">
            <label for="c-aliases">Also known as (one per line)</label>
            <Textarea
              id="c-aliases"
              v-model="aliasesText"
              rows="2"
              auto-resize
              :invalid="!!fieldErrors.aliases"
            />
            <small v-if="fieldErrors.aliases" class="field-error">{{ fieldErrors.aliases }}</small>
          </div>
          <div class="field">
            <label for="c-notes">Notes</label>
            <Textarea id="c-notes" v-model="notes" rows="3" auto-resize />
          </div>
          <div v-if="contact" class="field">
            <label for="c-status">Status</label>
            <Select v-model="status" input-id="c-status" :options="['active', 'archived']" />
          </div>
        </section>

        <Message v-if="formError && !Object.keys(fieldErrors).length" severity="error">{{
          formError
        }}</Message>
        <div class="row">
          <Button type="submit" :label="contact ? 'Save' : 'Create'" :loading="saving" />
          <Button label="Cancel" text severity="secondary" @click="emit('cancel')" />
        </div>
      </form>
    </template>
  </Card>
</template>

<style scoped>
section + section {
  margin-top: 1.5rem;
  padding-top: 1rem;
  border-top: 1px solid var(--p-content-border-color);
}
h2 {
  margin: 0 0 0.75rem;
  font-size: 1rem;
  font-weight: 600;
}
.kind {
  margin-bottom: 1rem;
}
.grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(min(14rem, 100%), 1fr));
  gap: 0.75rem;
}
.field {
  display: flex;
  flex-direction: column;
  gap: 0.35rem;
  margin-bottom: 0.5rem;
}
.field.wide {
  grid-column: 1 / -1;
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
.row {
  display: flex;
  gap: 0.5rem;
  margin-top: 1rem;
}
.field-error {
  color: var(--p-red-500);
}
</style>
