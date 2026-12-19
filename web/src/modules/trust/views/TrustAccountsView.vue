<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import Card from 'primevue/card'
import InputText from 'primevue/inputtext'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import SoleAuthoriser from '../components/SoleAuthoriser.vue'
import TrustHolidays from '../components/TrustHolidays.vue'
import {
  closeAccount,
  createAccount,
  listAccounts,
  sydneyToday,
  updateAccount,
  type TrustAccount,
} from '../api'

/**
 * The firm's general trust accounts. The name must say "law practice trust
 * account" (or "a/c"), as the rules require; the BSB and number identify
 * the account and do not change. An account closes only when every ledger
 * in it is at nothing.
 */
const auth = useAuthStore()
const canManage = computed(() => auth.can('trust.manage'))

const rows = ref<TrustAccount[]>([])
const loading = ref(false)
const failure = ref<string | null>(null)
const mode = ref<'none' | 'create' | 'edit'>('none')
const busy = ref(false)
const errors = ref<Record<string, string>>({})
const form = reactive({
  id: 0,
  version: 0,
  accountName: '',
  institutionName: '',
  bsb: '',
  accountNumber: '',
  openedOn: sydneyToday(),
  note: '',
})

async function load() {
  loading.value = true
  failure.value = null
  try {
    rows.value = await listAccounts()
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

onMounted(load)

function startCreate() {
  Object.assign(form, {
    id: 0,
    version: 0,
    accountName: '',
    institutionName: '',
    bsb: '',
    accountNumber: '',
    openedOn: sydneyToday(),
    note: '',
  })
  errors.value = {}
  mode.value = 'create'
}

function startEdit(account: TrustAccount) {
  Object.assign(form, { ...account })
  errors.value = {}
  mode.value = 'edit'
}

async function attempt(work: () => Promise<unknown>) {
  busy.value = true
  errors.value = {}
  try {
    await work()
    mode.value = 'none'
    await load()
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (isStale(e)) {
      failure.value = 'This account changed since you opened it. The list has been reloaded.'
      mode.value = 'none'
      await load()
    } else if (!Object.keys(errors.value).length) {
      failure.value = messageOf(e)
    }
  } finally {
    busy.value = false
  }
}

const save = () =>
  attempt(() =>
    mode.value === 'create'
      ? createAccount({
          accountName: form.accountName,
          institutionName: form.institutionName,
          bsb: form.bsb,
          accountNumber: form.accountNumber,
          openedOn: form.openedOn,
          note: form.note || undefined,
        })
      : updateAccount(form.id, {
          accountName: form.accountName,
          institutionName: form.institutionName,
          note: form.note,
          version: form.version,
        }),
  )
const close = (account: TrustAccount) => attempt(() => closeAccount(account.id, account.version))
</script>

<template>
  <div class="page">
    <div class="head">
      <h1>Trust accounts</h1>
      <Button v-if="canManage" label="Add account" icon="pi pi-plus" @click="startCreate" />
    </div>

    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

    <Card v-if="mode !== 'none'" class="block">
      <template #title>{{
        mode === 'create' ? 'Add trust account' : 'Edit trust account'
      }}</template>
      <template #content>
        <form class="grid" @submit.prevent="save">
          <label class="wide">
            Account name
            <InputText
              v-model="form.accountName"
              placeholder="Example Legal law practice trust account"
              :invalid="!!errors.accountName"
            />
            <small v-if="errors.accountName" class="error">{{ errors.accountName }}</small>
          </label>
          <label>
            Bank
            <InputText v-model="form.institutionName" :invalid="!!errors.institutionName" />
            <small v-if="errors.institutionName" class="error">{{ errors.institutionName }}</small>
          </label>
          <label>
            Opened on
            <InputText
              v-model="form.openedOn"
              type="date"
              :disabled="mode === 'edit'"
              :invalid="!!errors.openedOn"
            />
            <small v-if="errors.openedOn" class="error">{{ errors.openedOn }}</small>
          </label>
          <label>
            BSB
            <InputText
              v-model="form.bsb"
              placeholder="000-000"
              :disabled="mode === 'edit'"
              :invalid="!!errors.bsb"
            />
            <small v-if="errors.bsb" class="error">{{ errors.bsb }}</small>
          </label>
          <label>
            Account number
            <InputText
              v-model="form.accountNumber"
              :disabled="mode === 'edit'"
              :invalid="!!errors.accountNumber"
            />
            <small v-if="errors.accountNumber" class="error">{{ errors.accountNumber }}</small>
          </label>
          <label class="wide">
            Note
            <InputText v-model="form.note" />
          </label>
          <div class="wide row">
            <Button type="submit" label="Save" :loading="busy" />
            <Button label="Cancel" text severity="secondary" @click="mode = 'none'" />
          </div>
        </form>
      </template>
    </Card>

    <DataTable :value="rows" :loading="loading" data-key="id">
      <template #empty>No trust accounts yet.</template>
      <Column field="accountName" header="Name" />
      <Column field="institutionName" header="Bank" />
      <Column field="bsb" header="BSB" />
      <Column field="accountNumber" header="Account" />
      <Column field="openedOn" header="Opened" />
      <Column header="">
        <template #body="{ data }">
          <Tag
            v-if="data.status === 'closed'"
            :value="`Closed ${data.closedOn}`"
            severity="secondary"
          />
          <template v-else-if="canManage">
            <Button label="Edit" text size="small" @click="startEdit(data)" />
            <Button label="Close" text size="small" severity="danger" @click="close(data)" />
          </template>
        </template>
      </Column>
    </DataTable>

    <SoleAuthoriser />
    <TrustHolidays />
  </div>
</template>

<style scoped>
.head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 1rem;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.block {
  margin-bottom: 1rem;
}
.row {
  display: flex;
  gap: 0.5rem;
}
.grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.75rem;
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
