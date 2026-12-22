<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import Checkbox from 'primevue/checkbox'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import { listStaff, type StaffMember } from '@/modules/admin/api'
import { listClassification, type ClassificationRecord } from '@/modules/setup/api'
import { getEnquiry, mayBeClients, nameOfParty, type Enquiry } from '@/modules/clients/intake'
import { choicesOf, listSetup, openMatter, type CustomField, type MatterInput } from '../api'

/**
 * Open a matter from an accepted (or converted) enquiry. Its prospective
 * clients become the matter's clients; an accepted enquiry is converted on
 * the way.
 */
const route = useRoute()
const router = useRouter()
const auth = useAuthStore()

const canRestrict = computed(() => auth.can('matters.walls'))

const enquiryId = Number(route.query.enquiryId) || 0
const enquiry = ref<Enquiry | null>(null)
const staff = ref<StaffMember[]>([])
const types = ref<ClassificationRecord[]>([])
const fields = ref<CustomField[]>([])

const loading = ref(true)
const saving = ref(false)
const failure = ref<string | null>(null)
const errors = ref<Record<string, string>>({})

const form = reactive({
  title: '',
  description: '',
  matterTypeId: '' as number | '',
  responsibleStaffId: '' as number | '',
  openedOn: new Date().toISOString().slice(0, 10),
  restricted: false,
  customFields: {} as Record<string, string>,
})

const ready = computed(
  () => enquiry.value && ['accepted', 'converted'].includes(enquiry.value.status),
)

const clientsToBe = computed(() =>
  (enquiry.value?.parties ?? [])
    .filter((p) => p.role === 'prospective_client')
    .map((p) => `${nameOfParty(p)} (${p.contactId ? 'already in your records' : 'new'})`)
    .join(', '),
)
/** Opening the matter makes the client records, so this is the last chance to link. */
const unanswered = computed(() =>
  enquiry.value?.status === 'accepted' ? mayBeClients(enquiry.value) : [],
)

const fieldsShown = computed(() =>
  fields.value
    .filter((f) => f.isActive && (f.matterTypeId === '' || f.matterTypeId === form.matterTypeId))
    .sort((a, b) => a.sortOrder - b.sortOrder),
)

const staffOptions = computed(() =>
  staff.value
    .filter((s) => s.status === 'active')
    .map((s) => ({ label: s.displayName, value: s.id })),
)

onMounted(async () => {
  if (!enquiryId) {
    failure.value = 'Open a matter from its enquiry.'
    loading.value = false
    return
  }
  try {
    enquiry.value = await getEnquiry(enquiryId)
    form.title = enquiry.value.summary.slice(0, 255)
    form.matterTypeId = enquiry.value.matterTypeId
    form.responsibleStaffId = enquiry.value.assignedStaffId
    // Pick lists the user may lack permission for are simply left empty.
    const [staffPage, typeList, fieldList] = await Promise.all([
      auth.can('staff.view') ? listStaff(1, 100) : Promise.resolve(null),
      auth.can('setup.view') ? listClassification('matter-types') : Promise.resolve([]),
      auth.can('setup.view') ? listSetup<CustomField>('matter-custom-fields') : Promise.resolve([]),
    ])
    staff.value = staffPage?.items ?? []
    types.value = typeList
    fields.value = fieldList
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
})

async function save() {
  saving.value = true
  failure.value = null
  errors.value = {}
  const input: MatterInput = {
    enquiryId,
    title: form.title,
    description: form.description,
    openedOn: form.openedOn,
    matterTypeId: form.matterTypeId || 0,
    responsibleStaffId: form.responsibleStaffId || 0,
    customFields: form.customFields,
  }
  if (canRestrict.value) input.restricted = form.restricted
  try {
    const matter = await openMatter(input)
    router.push({ name: 'matter', params: { id: matter.id } })
  } catch (e) {
    failure.value = messageOf(e)
    errors.value = fieldErrorsOf(e)
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <div class="page">
    <header class="head">
      <Button
        icon="pi pi-arrow-left"
        text
        aria-label="Back to the enquiry"
        @click="
          enquiryId
            ? router.push({ name: 'enquiry', params: { id: enquiryId } })
            : router.push({ name: 'matters' })
        "
      />
      <h1>Open a matter</h1>
    </header>

    <Message v-if="failure" severity="error">{{ failure }}</Message>
    <Message v-if="enquiry && !ready" severity="warn" :closable="false">
      This enquiry is {{ enquiry.status }}. A matter can only be opened once the conflict check is
      cleared and the enquiry is accepted.
    </Message>

    <Card v-if="!loading && enquiry && ready">
      <template #title>From the enquiry of {{ enquiry.receivedAt.slice(0, 10) }}</template>
      <template #subtitle>Clients: {{ clientsToBe }}</template>
      <template #content>
        <Message v-if="unanswered.length" severity="warn" :closable="false">
          {{ unanswered.map(nameOfParty).join(', ') }} may already be in your records.
          <RouterLink :to="{ name: 'enquiry', params: { id: enquiry.id } }"
            >Go back to the enquiry</RouterLink
          >
          and choose the match there, or opening this matter makes a second record.
        </Message>
        <form class="grid" @submit.prevent="save">
          <label class="wide">
            Title
            <InputText v-model="form.title" maxlength="255" :invalid="!!errors.title" />
            <small v-if="errors.title" class="error">{{ errors.title }}</small>
          </label>
          <label class="wide">
            Description
            <Textarea v-model="form.description" rows="3" auto-resize />
          </label>
          <label>
            Matter type
            <Select
              v-model="form.matterTypeId"
              :options="types"
              option-label="name"
              option-value="id"
              show-clear
              placeholder="None"
              :invalid="!!errors.matterTypeId"
            />
            <small v-if="errors.matterTypeId" class="error">{{ errors.matterTypeId }}</small>
          </label>
          <label>
            Responsible
            <Select
              v-model="form.responsibleStaffId"
              :options="staffOptions"
              option-label="label"
              option-value="value"
              show-clear
              filter
              placeholder="Nobody yet"
              :invalid="!!errors.responsibleStaffId"
            />
            <small v-if="errors.responsibleStaffId" class="error">{{
              errors.responsibleStaffId
            }}</small>
          </label>
          <label>
            Opened on
            <InputText v-model="form.openedOn" type="date" :invalid="!!errors.openedOn" />
          </label>
          <label v-if="canRestrict" class="check">
            <Checkbox v-model="form.restricted" binary />
            Restricted: only people given access can see it
          </label>

          <template v-for="f in fieldsShown" :key="f.id">
            <label>
              {{ f.label }}<span v-if="f.isRequired"> *</span>
              <Select
                v-if="f.fieldType === 'choice'"
                v-model="form.customFields[f.fieldKey]"
                :options="choicesOf(f)"
                show-clear
              />
              <Select
                v-else-if="f.fieldType === 'yes_no'"
                v-model="form.customFields[f.fieldKey]"
                :options="[
                  { label: 'Yes', value: 'yes' },
                  { label: 'No', value: 'no' },
                ]"
                option-label="label"
                option-value="value"
                show-clear
              />
              <InputText
                v-else
                v-model="form.customFields[f.fieldKey]"
                :type="
                  f.fieldType === 'date' ? 'date' : f.fieldType === 'number' ? 'number' : 'text'
                "
              />
            </label>
          </template>
          <small v-if="errors.customFields" class="error wide">{{ errors.customFields }}</small>

          <div class="wide">
            <Button type="submit" label="Open matter" icon="pi pi-folder-open" :loading="saving" />
          </div>
        </form>
      </template>
    </Card>
  </div>
</template>

<style scoped>
.head {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  margin-bottom: 1rem;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(18rem, 1fr));
  gap: 1rem;
}
.grid label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.grid label.check {
  flex-direction: row;
  align-items: center;
  gap: 0.5rem;
}
.wide {
  grid-column: 1 / -1;
}
.error {
  color: var(--p-red-500);
}
</style>
