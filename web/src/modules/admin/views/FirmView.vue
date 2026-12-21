<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import Card from 'primevue/card'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Button from 'primevue/button'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useToast } from 'primevue/usetoast'
import { useAuthStore } from '@/stores/auth'
import ToggleSwitch from 'primevue/toggleswitch'
import InputNumber from 'primevue/inputnumber'
import {
  getFirm,
  getSecuritySettings,
  saveSecuritySettings,
  updateFirm,
  type Firm,
  type FirmInput,
  type SecuritySettings,
} from '../api'
import { fieldErrorsOf, isStale, messageOf } from '../errors'
import FirmExportCard from '../components/FirmExportCard.vue'
import MalwareScannerCard from '../components/MalwareScannerCard.vue'

const auth = useAuthStore()
const toast = useToast()

const firm = ref<Firm | null>(null)
const failure = ref<string | null>(null)
const saving = ref(false)
const fieldErrors = ref<Record<string, string>>({})
const form = reactive<FirmInput>({ name: '', timezone: 'Australia/Sydney', locale: 'en_AU' })
const canUpdate = computed(() => auth.can('firm.update'))
const canManageSettings = computed(() => auth.can('firm.settings.manage'))

const security = ref<SecuritySettings | null>(null)
const savingSecurity = ref(false)

async function loadSecurity() {
  try {
    security.value = await getSecuritySettings()
  } catch (e) {
    failure.value = messageOf(e)
  }
}

async function saveSecurity(changes: Partial<Pick<SecuritySettings, 'requireTwoStep' | 'idleMinutes'>>) {
  savingSecurity.value = true
  try {
    security.value = await saveSecuritySettings(changes)
    toast.add({ severity: 'success', summary: 'Sign-in rules saved', life: 3000 })
  } catch (e) {
    toast.add({ severity: 'error', summary: 'Not saved', detail: messageOf(e), life: 6000 })
    await loadSecurity()
  } finally {
    savingSecurity.value = false
  }
}

// The browser's own list, so it matches what the JVM accepts closely enough;
// the API is the one that validates.
const timezones = Intl.supportedValuesOf('timeZone')
const locales = [
  'en_AU',
  'en_GB',
  'en_US',
  'en_CA',
  'en_IN',
  'en_PK',
  'ar_AE',
  'ur_PK',
  'fr_FR',
  'de_DE',
]

async function load() {
  try {
    firm.value = await getFirm()
    Object.assign(form, {
      name: firm.value.name,
      timezone: firm.value.timezone,
      locale: firm.value.locale,
    })
  } catch (e) {
    failure.value = messageOf(e)
  }
}

onMounted(() => Promise.all([load(), loadSecurity()]))

async function save() {
  saving.value = true
  failure.value = null
  fieldErrors.value = {}
  try {
    // The version it was loaded at, so a save made in the meantime by
    // someone else is refused instead of silently overwritten.
    firm.value = await updateFirm({ ...form, version: firm.value?.version })
    // The menu bar shows the firm's name from the session.
    if (auth.firm) auth.firm.name = firm.value.name
    toast.add({ severity: 'success', summary: 'Firm updated', life: 3000 })
  } catch (e) {
    if (isStale(e)) {
      toast.add({ severity: 'warn', summary: 'Not saved', detail: messageOf(e), life: 6000 })
      await load()
      return
    }
    failure.value = messageOf(e)
    fieldErrors.value = fieldErrorsOf(e)
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <div class="page">
    <h1>Firm</h1>
    <Message v-if="failure" severity="error">{{ failure }}</Message>

    <div v-if="firm" class="grid">
      <Card>
        <template #title>Details</template>
        <template #content>
          <form class="form" @submit.prevent="save">
            <label for="f-name">Name</label>
            <InputText
              id="f-name"
              v-model="form.name"
              :disabled="!canUpdate"
              :invalid="!!fieldErrors.name"
              required
            />
            <small v-if="fieldErrors.name" class="field-error">{{ fieldErrors.name }}</small>

            <label for="f-timezone">Timezone</label>
            <Select
              v-model="form.timezone"
              input-id="f-timezone"
              :options="timezones"
              filter
              :disabled="!canUpdate"
              :invalid="!!fieldErrors.timezone"
              fluid
            />
            <small v-if="fieldErrors.timezone" class="field-error">{{
              fieldErrors.timezone
            }}</small>

            <label for="f-locale">Locale</label>
            <Select
              v-model="form.locale"
              input-id="f-locale"
              :options="locales"
              editable
              :disabled="!canUpdate"
              :invalid="!!fieldErrors.locale"
              fluid
            />
            <small v-if="fieldErrors.locale" class="field-error">{{ fieldErrors.locale }}</small>

            <label>Identifier</label>
            <code>{{ firm.slug }}</code>

            <Button
              v-if="canUpdate"
              type="submit"
              label="Save"
              icon="pi pi-check"
              :loading="saving"
            />
          </form>
        </template>
      </Card>

      <Card v-if="security">
        <template #title>Sign-in rules</template>
        <template #content>
          <div class="setting">
            <ToggleSwitch
              v-model="security.requireTwoStep"
              input-id="f-require-two-step"
              :disabled="!canManageSettings || savingSecurity"
              @update:model-value="(v: boolean) => saveSecurity({ requireTwoStep: v })"
            />
            <label for="f-require-two-step">Everyone must use two-step sign-in</label>
          </div>
          <p class="muted">
            People who have not set it up are asked to straight after their password, and cannot
            go further until they do.
          </p>
          <form class="form" @submit.prevent="saveSecurity({ idleMinutes: security.idleMinutes })">
            <label for="f-idle">Sign out after this many minutes without activity</label>
            <InputNumber
              v-model="security.idleMinutes"
              input-id="f-idle"
              :min="security.idleRange.min"
              :max="security.idleRange.max"
              :disabled="!canManageSettings"
              show-buttons
            />
            <small class="muted"
              >From {{ security.idleRange.min }} to {{ security.idleRange.max }}. People are warned a
              minute before.</small
            >
            <Button
              v-if="canManageSettings"
              type="submit"
              label="Save"
              icon="pi pi-check"
              :loading="savingSecurity"
            />
          </form>
        </template>
      </Card>

      <FirmExportCard v-if="auth.can('firm.export')" />

      <MalwareScannerCard v-if="canManageSettings" />

      <Card>
        <template #title>Domains</template>
        <template #content>
          <p class="muted">The addresses this firm is reached on.</p>
          <ul class="domains">
            <li v-for="d in firm.domains" :key="d.domain">
              <code>{{ d.domain }}</code>
              <Tag v-if="d.isPrimary" value="primary" severity="info" />
              <Tag v-if="!d.isActive" value="inactive" severity="warn" />
            </li>
          </ul>
        </template>
      </Card>
    </div>
  </div>
</template>

<style scoped>
h1 {
  margin: 0 0 1rem;
  font-size: 1.5rem;
}
.grid {
  display: grid;
  grid-template-columns: minmax(0, 1fr);
  gap: 1rem;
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
.form button {
  margin-top: 1rem;
  align-self: flex-start;
}
.muted {
  color: var(--p-text-muted-color);
}
.domains {
  list-style: none;
  padding: 0;
  margin: 0;
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
.domains li {
  display: flex;
  align-items: center;
  gap: 0.5rem;
}
.setting {
  display: flex;
  align-items: center;
  gap: 0.75rem;
}
.field-error {
  color: var(--p-red-500);
}
</style>
