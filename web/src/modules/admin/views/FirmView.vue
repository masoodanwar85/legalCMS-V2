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
import { getFirm, updateFirm, type Firm, type FirmInput } from '../api'
import { messageOf } from '../errors'

const auth = useAuthStore()
const toast = useToast()

const firm = ref<Firm | null>(null)
const failure = ref<string | null>(null)
const saving = ref(false)
const form = reactive<FirmInput>({ name: '', timezone: 'UTC', locale: 'en_US' })
const canUpdate = computed(() => auth.can('firm.update'))

// The browser's own list, so it matches what the JVM accepts closely enough;
// the API is the one that validates.
const timezones = Intl.supportedValuesOf('timeZone')
const locales = [
  'en_US',
  'en_GB',
  'en_AU',
  'en_CA',
  'en_IN',
  'en_PK',
  'ar_AE',
  'ur_PK',
  'fr_FR',
  'de_DE',
]

onMounted(async () => {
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
})

async function save() {
  saving.value = true
  failure.value = null
  try {
    firm.value = await updateFirm({ ...form })
    // The menu bar shows the firm's name from the session.
    if (auth.firm) auth.firm.name = firm.value.name
    toast.add({ severity: 'success', summary: 'Firm updated', life: 3000 })
  } catch (e) {
    failure.value = messageOf(e)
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
            <InputText id="f-name" v-model="form.name" :disabled="!canUpdate" required />

            <label for="f-timezone">Timezone</label>
            <Select
              v-model="form.timezone"
              input-id="f-timezone"
              :options="timezones"
              filter
              :disabled="!canUpdate"
              fluid
            />

            <label for="f-locale">Locale</label>
            <Select
              v-model="form.locale"
              input-id="f-locale"
              :options="locales"
              editable
              :disabled="!canUpdate"
              fluid
            />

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
  grid-template-columns: repeat(auto-fit, minmax(320px, 1fr));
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
</style>
