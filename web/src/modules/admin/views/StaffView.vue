<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { useRoute } from 'vue-router'
import DataTable, { type DataTablePageEvent } from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import Dialog from 'primevue/dialog'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import MultiSelect from 'primevue/multiselect'
import SelectButton from 'primevue/selectbutton'
import ToggleSwitch from 'primevue/toggleswitch'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useToast } from 'primevue/usetoast'
import type { User } from '@/api/types'
import { useAuthStore } from '@/stores/auth'
import {
  createCertificate,
  createStaff,
  getStaff,
  listReference,
  listStaff,
  listUsers,
  updateCertificate,
  updateStaff,
  type CertificateInput,
  type PractisingCertificate,
  type ReferenceRecord,
  type StaffInput,
  type StaffMember,
} from '../api'
import { fieldErrorsOf, isStale, messageOf } from '../errors'

const auth = useAuthStore()
const toast = useToast()
const route = useRoute()

const staff = ref<StaffMember[]>([])
const total = ref(0)
const page = ref(1)
const perPage = ref(25)
const loading = ref(false)
const failure = ref<string | null>(null)

const offices = ref<ReferenceRecord[]>([])
const departments = ref<ReferenceRecord[]>([])
const jobTitles = ref<ReferenceRecord[]>([])
const users = ref<User[]>([])

const canCreate = computed(() => auth.can('staff.create'))
const canUpdate = computed(() => auth.can('staff.update'))

async function load() {
  loading.value = true
  failure.value = null
  try {
    const result = await listStaff(page.value, perPage.value)
    staff.value = result.items
    total.value = result.meta.total
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

function onPage(event: DataTablePageEvent) {
  page.value = event.page + 1
  perPage.value = event.rows
  load()
}

onMounted(async () => {
  await load()
  try {
    ;[offices.value, departments.value, jobTitles.value] = await Promise.all([
      listReference('offices'),
      listReference('departments'),
      listReference('job-titles'),
    ])
  } catch {
    // Without the lists the dialog simply offers nothing to pick.
  }
  // A link in a certificate reminder opens the person it is about.
  const wanted = Number(route.query.person)
  if (wanted > 0 && canUpdate.value) openEdit({ id: wanted })
  if (auth.can('users.view')) {
    try {
      users.value = (await listUsers(1, 100)).items
    } catch {
      // Linking a login is optional.
    }
  }
})

/**
 * What the dialog may offer: active ones, plus whatever this person already
 * has, so an inactive office they work from still shows as selected.
 */
function offered(list: ReferenceRecord[], keep: number[]) {
  return list.filter((r) => r.isActive || keep.includes(r.id))
}

// ---- the create / edit dialog -------------------------------------------

const dialogOpen = ref(false)
const editing = ref<StaffMember | null>(null)
const saving = ref(false)
const formError = ref<string | null>(null)
const fieldErrors = ref<Record<string, string>>({})
const showFormError = computed(() => !!formError.value && !Object.keys(fieldErrors.value).length)

const blank = (): StaffInput => ({
  firstName: '',
  lastName: '',
  preferredName: '',
  initials: '',
  email: '',
  phone: '',
  isFeeEarner: false,
  status: 'active',
  startedOn: '',
  endedOn: '',
  jobTitleId: 0,
  userId: 0,
  officeIds: [],
  primaryOfficeId: 0,
  departmentIds: [],
})
const form = reactive<StaffInput>(blank())

const statusOptions = [
  { label: 'Active', value: 'active' },
  { label: 'Inactive', value: 'inactive' },
]

const officeChoices = computed(() => offered(offices.value, form.officeIds))
const departmentChoices = computed(() => offered(departments.value, form.departmentIds))
const titleChoices = computed(() => [
  { id: 0, name: 'None' },
  ...offered(jobTitles.value, form.jobTitleId ? [form.jobTitleId] : []),
])
const userChoices = computed(() => [
  { id: 0, label: 'No login' },
  ...users.value.map((u) => ({ id: u.id, label: `${u.name} (${u.email})` })),
])
const primaryChoices = computed(() => offices.value.filter((o) => form.officeIds.includes(o.id)))

function openCreate() {
  editing.value = null
  Object.assign(form, blank())
  certificates.value = []
  formError.value = null
  fieldErrors.value = {}
  dialogOpen.value = true
}

async function openEdit(row: Pick<StaffMember, 'id'>) {
  formError.value = null
  fieldErrors.value = {}
  try {
    // The full record, with certificates and the current version.
    const person = await getStaff(row.id)
    editing.value = person
    Object.assign(form, {
      firstName: person.firstName,
      lastName: person.lastName,
      preferredName: person.preferredName,
      initials: person.initials,
      email: person.email,
      phone: person.phone,
      isFeeEarner: person.isFeeEarner,
      status: person.status,
      startedOn: person.startedOn,
      endedOn: person.endedOn,
      jobTitleId: person.jobTitleId || 0,
      userId: person.userId || 0,
      officeIds: person.offices.map((o) => o.id),
      primaryOfficeId: person.offices.find((o) => o.isPrimary)?.id ?? 0,
      departmentIds: person.departments.map((d) => d.id),
    })
    certificates.value = person.certificates ?? []
    dialogOpen.value = true
  } catch (e) {
    toast.add({ severity: 'error', summary: 'Could not open', detail: messageOf(e), life: 5000 })
  }
}

async function save() {
  saving.value = true
  formError.value = null
  fieldErrors.value = {}
  try {
    if (editing.value) {
      editing.value = await updateStaff(editing.value.id, {
        ...form,
        version: editing.value.version,
      })
      toast.add({
        severity: 'success',
        summary: 'Staff updated',
        detail: editing.value.displayName,
        life: 3000,
      })
    } else {
      const created = await createStaff({ ...form })
      toast.add({
        severity: 'success',
        summary: 'Staff added',
        detail: created.displayName,
        life: 3000,
      })
    }
    dialogOpen.value = false
    await load()
  } catch (e) {
    if (isStale(e)) {
      dialogOpen.value = false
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

// ---- practising certificates (edit only) ---------------------------------

const certificates = ref<PractisingCertificate[]>([])
const certEditing = ref<PractisingCertificate | null>(null)
const certOpen = ref(false)
const certSaving = ref(false)
const certError = ref<string | null>(null)
const certFieldErrors = ref<Record<string, string>>({})
const blankCert = (): CertificateInput => ({
  jurisdiction: 'NSW',
  category: '',
  certificateNumber: '',
  conditions: '',
  validFrom: '',
  validTo: '',
})
const cert = reactive<CertificateInput>(blankCert())

function openCert(existing: PractisingCertificate | null) {
  certEditing.value = existing
  Object.assign(
    cert,
    existing
      ? {
          jurisdiction: existing.jurisdiction,
          category: existing.category,
          certificateNumber: existing.certificateNumber,
          conditions: existing.conditions,
          validFrom: existing.validFrom,
          validTo: existing.validTo,
        }
      : blankCert(),
  )
  certError.value = null
  certFieldErrors.value = {}
  certOpen.value = true
}

async function saveCert() {
  if (!editing.value) return
  certSaving.value = true
  certError.value = null
  certFieldErrors.value = {}
  try {
    if (certEditing.value) {
      await updateCertificate(certEditing.value.id, { ...cert, version: certEditing.value.version })
    } else {
      await createCertificate({ ...cert, staffId: editing.value.id })
    }
    certOpen.value = false
    certificates.value = (await getStaff(editing.value.id)).certificates ?? []
  } catch (e) {
    certError.value = messageOf(e)
    certFieldErrors.value = fieldErrorsOf(e)
  } finally {
    certSaving.value = false
  }
}

const today = new Date().toISOString().slice(0, 10)
const isCurrent = (c: PractisingCertificate) => c.validFrom <= today && c.validTo >= today
</script>

<template>
  <div class="page">
    <header class="head">
      <h1>Staff</h1>
      <Button v-if="canCreate" label="New staff member" icon="pi pi-plus" @click="openCreate" />
    </header>

    <Message v-if="failure" severity="error">{{ failure }}</Message>

    <DataTable
      :value="staff"
      :loading="loading"
      lazy
      paginator
      :rows="perPage"
      :total-records="total"
      :rows-per-page-options="[10, 25, 50]"
      data-key="id"
      @page="onPage"
    >
      <Column field="displayName" header="Name" />
      <Column field="initials" header="Initials" />
      <Column header="Job title">
        <template #body="{ data }">
          {{
            (data as StaffMember).jobTitle
              ? ((data as StaffMember).jobTitle as { name: string }).name
              : ''
          }}
        </template>
      </Column>
      <Column header="Offices">
        <template #body="{ data }">
          <span class="tags">
            <Tag
              v-for="office in (data as StaffMember).offices"
              :key="office.id"
              :value="office.name"
              :severity="office.isPrimary ? 'info' : 'secondary'"
            />
          </span>
        </template>
      </Column>
      <Column header="Fee earner">
        <template #body="{ data }">
          <i v-if="(data as StaffMember).isFeeEarner" class="pi pi-check" aria-label="Fee earner" />
        </template>
      </Column>
      <Column header="Status">
        <template #body="{ data }">
          <Tag
            :value="(data as StaffMember).status"
            :severity="(data as StaffMember).status === 'active' ? 'success' : 'warn'"
          />
        </template>
      </Column>
      <Column v-if="canUpdate" header="" class="actions">
        <template #body="{ data }">
          <Button
            icon="pi pi-pencil"
            text
            rounded
            :aria-label="`Edit ${(data as StaffMember).displayName}`"
            @click="openEdit(data as StaffMember)"
          />
        </template>
      </Column>
      <template #empty>No staff yet.</template>
    </DataTable>

    <Dialog
      v-model:visible="dialogOpen"
      modal
      :header="editing ? `Edit ${editing.displayName}` : 'New staff member'"
      class="form-dialog"
    >
      <form class="form" @submit.prevent="save">
        <Message v-if="showFormError" severity="error">{{ formError }}</Message>

        <div class="grid">
          <div class="field">
            <label for="s-first">First name</label>
            <InputText
              id="s-first"
              v-model="form.firstName"
              :invalid="!!fieldErrors.firstName"
              required
            />
            <small v-if="fieldErrors.firstName" class="field-error">{{
              fieldErrors.firstName
            }}</small>
          </div>
          <div class="field">
            <label for="s-last">Last name</label>
            <InputText
              id="s-last"
              v-model="form.lastName"
              :invalid="!!fieldErrors.lastName"
              required
            />
            <small v-if="fieldErrors.lastName" class="field-error">{{
              fieldErrors.lastName
            }}</small>
          </div>
          <div class="field">
            <label for="s-preferred">Preferred name</label>
            <InputText id="s-preferred" v-model="form.preferredName" />
          </div>
          <div class="field">
            <label for="s-initials">Initials</label>
            <InputText id="s-initials" v-model="form.initials" :invalid="!!fieldErrors.initials" />
            <small v-if="fieldErrors.initials" class="field-error">{{
              fieldErrors.initials
            }}</small>
          </div>
          <div class="field">
            <label for="s-email">Email</label>
            <InputText
              id="s-email"
              v-model="form.email"
              type="email"
              :invalid="!!fieldErrors.email"
            />
            <small v-if="fieldErrors.email" class="field-error">{{ fieldErrors.email }}</small>
          </div>
          <div class="field">
            <label for="s-phone">Phone</label>
            <InputText id="s-phone" v-model="form.phone" />
          </div>
          <div class="field">
            <label for="s-title">Job title</label>
            <Select
              v-model="form.jobTitleId"
              input-id="s-title"
              :options="titleChoices"
              option-label="name"
              option-value="id"
              :invalid="!!fieldErrors.jobTitleId"
              fluid
            />
            <small v-if="fieldErrors.jobTitleId" class="field-error">{{
              fieldErrors.jobTitleId
            }}</small>
          </div>
          <div class="field">
            <label for="s-user">Login</label>
            <Select
              v-model="form.userId"
              input-id="s-user"
              :options="userChoices"
              option-label="label"
              option-value="id"
              filter
              :invalid="!!fieldErrors.userId"
              fluid
            />
            <small v-if="fieldErrors.userId" class="field-error">{{ fieldErrors.userId }}</small>
          </div>
          <div class="field">
            <label for="s-offices">Offices</label>
            <MultiSelect
              v-model="form.officeIds"
              input-id="s-offices"
              :options="officeChoices"
              option-label="name"
              option-value="id"
              display="chip"
              placeholder="None"
              :invalid="!!fieldErrors.officeIds"
              fluid
            />
            <small v-if="fieldErrors.officeIds" class="field-error">{{
              fieldErrors.officeIds
            }}</small>
          </div>
          <div class="field">
            <label for="s-primary">Primary office</label>
            <Select
              v-model="form.primaryOfficeId"
              input-id="s-primary"
              :options="primaryChoices"
              option-label="name"
              option-value="id"
              placeholder="First listed"
              :disabled="!form.officeIds.length"
              :invalid="!!fieldErrors.primaryOfficeId"
              fluid
            />
            <small v-if="fieldErrors.primaryOfficeId" class="field-error">
              {{ fieldErrors.primaryOfficeId }}
            </small>
          </div>
          <div class="field">
            <label for="s-departments">Departments</label>
            <MultiSelect
              v-model="form.departmentIds"
              input-id="s-departments"
              :options="departmentChoices"
              option-label="name"
              option-value="id"
              display="chip"
              placeholder="None"
              :invalid="!!fieldErrors.departmentIds"
              fluid
            />
            <small v-if="fieldErrors.departmentIds" class="field-error">{{
              fieldErrors.departmentIds
            }}</small>
          </div>
          <div class="field">
            <label for="s-fee">Fee earner</label>
            <ToggleSwitch v-model="form.isFeeEarner" input-id="s-fee" />
          </div>
          <div class="field">
            <label for="s-started">Started</label>
            <InputText
              id="s-started"
              v-model="form.startedOn"
              type="date"
              :invalid="!!fieldErrors.startedOn"
            />
            <small v-if="fieldErrors.startedOn" class="field-error">{{
              fieldErrors.startedOn
            }}</small>
          </div>
          <div class="field">
            <label for="s-ended">Ended</label>
            <InputText
              id="s-ended"
              v-model="form.endedOn"
              type="date"
              :invalid="!!fieldErrors.endedOn"
            />
            <small v-if="fieldErrors.endedOn" class="field-error">{{ fieldErrors.endedOn }}</small>
          </div>
        </div>

        <template v-if="editing">
          <label>Status</label>
          <SelectButton
            v-model="form.status"
            :options="statusOptions"
            option-label="label"
            option-value="value"
            :allow-empty="false"
          />

          <div class="cert-head">
            <h3>Practising certificates</h3>
            <Button label="Add" icon="pi pi-plus" size="small" text @click="openCert(null)" />
          </div>
          <DataTable :value="certificates" data-key="id" size="small">
            <Column field="jurisdiction" header="Jurisdiction" />
            <Column field="category" header="Category" />
            <Column header="Valid">
              <template #body="{ data }">
                {{ (data as PractisingCertificate).validFrom }} to
                {{ (data as PractisingCertificate).validTo }}
                <Tag
                  v-if="isCurrent(data as PractisingCertificate)"
                  value="current"
                  severity="success"
                />
              </template>
            </Column>
            <Column header="" class="actions">
              <template #body="{ data }">
                <Button
                  icon="pi pi-pencil"
                  text
                  rounded
                  size="small"
                  :aria-label="`Edit certificate from ${(data as PractisingCertificate).validFrom}`"
                  @click="openCert(data as PractisingCertificate)"
                />
              </template>
            </Column>
            <template #empty>None recorded.</template>
          </DataTable>
        </template>

        <div class="buttons">
          <Button label="Cancel" severity="secondary" text @click="dialogOpen = false" />
          <Button type="submit" :label="editing ? 'Save' : 'Create'" :loading="saving" />
        </div>
      </form>
    </Dialog>

    <Dialog
      v-model:visible="certOpen"
      modal
      :header="certEditing ? 'Edit practising certificate' : 'New practising certificate'"
      class="form-dialog"
    >
      <form class="form" @submit.prevent="saveCert">
        <Message v-if="certError && !Object.keys(certFieldErrors).length" severity="error">
          {{ certError }}
        </Message>

        <label for="c-jurisdiction">Jurisdiction</label>
        <InputText
          id="c-jurisdiction"
          v-model="cert.jurisdiction"
          :invalid="!!certFieldErrors.jurisdiction"
        />
        <small v-if="certFieldErrors.jurisdiction" class="field-error">{{
          certFieldErrors.jurisdiction
        }}</small>

        <label for="c-category">Category</label>
        <InputText
          id="c-category"
          v-model="cert.category"
          placeholder="As shown on the certificate"
        />

        <label for="c-number">Certificate number</label>
        <InputText id="c-number" v-model="cert.certificateNumber" />

        <label for="c-from">Valid from</label>
        <InputText
          id="c-from"
          v-model="cert.validFrom"
          type="date"
          :invalid="!!certFieldErrors.validFrom"
        />
        <small v-if="certFieldErrors.validFrom" class="field-error">{{
          certFieldErrors.validFrom
        }}</small>

        <label for="c-to">Valid to</label>
        <InputText
          id="c-to"
          v-model="cert.validTo"
          type="date"
          :invalid="!!certFieldErrors.validTo"
        />
        <small v-if="certFieldErrors.validTo" class="field-error">{{
          certFieldErrors.validTo
        }}</small>

        <label for="c-conditions">Conditions</label>
        <Textarea id="c-conditions" v-model="cert.conditions" rows="3" auto-resize />

        <div class="buttons">
          <Button label="Cancel" severity="secondary" text @click="certOpen = false" />
          <Button type="submit" label="Save" :loading="certSaving" />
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
  margin-bottom: 1rem;
}
.head h1 {
  margin: 0;
  font-size: 1.5rem;
}
.tags {
  display: inline-flex;
  flex-wrap: wrap;
  gap: 0.25rem;
}
.form {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
.form label {
  font-weight: 500;
  margin-top: 0.5rem;
}
.grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0 1rem;
}
.field {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.cert-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-top: 1rem;
}
.cert-head h3 {
  margin: 0;
  font-size: 1.1rem;
}
.field-error {
  color: var(--p-red-500);
}
.buttons {
  display: flex;
  justify-content: flex-end;
  gap: 0.5rem;
  margin-top: 1rem;
}
</style>
