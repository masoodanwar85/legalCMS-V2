<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import type { Matter } from '@/modules/matters/api'
import {
  createLedger,
  formatMoney,
  isDebit,
  listAccounts,
  matterTrust,
  type MatterTrust,
  type TrustAccount,
} from '../api'

/**
 * A matter's trust money: a ledger for each person money is held for, and
 * what each holds. Open a ledger here; receipts and payments are made on the
 * ledger's own page.
 */
const props = defineProps<{ matter: Matter }>()

const auth = useAuthStore()
const canOpen = computed(() => auth.can('trust.receipt'))

const summary = ref<MatterTrust | null>(null)
const accounts = ref<TrustAccount[]>([])
const failure = ref<string | null>(null)
const opening = ref(false)
const busy = ref(false)
const errors = ref<Record<string, string>>({})
const form = reactive({
  trustAccountId: null as number | null,
  clientId: null as number | null,
  personName: '',
  personAddress: '',
})

const accountOptions = computed(() =>
  accounts.value
    .filter((a) => a.status === 'open')
    .map((a) => ({ label: `${a.accountName} (${a.bsb} ${a.accountNumber})`, value: a.id })),
)
const clientOptions = computed(() =>
  props.matter.clients.map((c) => ({ label: c.name, value: c.clientId })),
)

async function load() {
  failure.value = null
  try {
    summary.value = await matterTrust(props.matter.id)
  } catch (e) {
    failure.value = messageOf(e)
  }
}

watch(() => props.matter.id, load, { immediate: true })

async function startOpen() {
  errors.value = {}
  try {
    accounts.value = await listAccounts()
  } catch (e) {
    failure.value = messageOf(e)
    return
  }
  const primary = props.matter.clients.find((c) => c.isPrimary)
  Object.assign(form, {
    trustAccountId: accountOptions.value[0]?.value ?? null,
    clientId: primary?.clientId ?? null,
    personName: primary?.name ?? '',
    personAddress: '',
  })
  opening.value = true
}

function pickClient(clientId: number | null) {
  const picked = props.matter.clients.find((c) => c.clientId === clientId)
  if (picked) form.personName = picked.name
}

async function save() {
  busy.value = true
  errors.value = {}
  try {
    await createLedger({
      trustAccountId: form.trustAccountId ?? 0,
      matterId: props.matter.id,
      clientId: form.clientId ?? undefined,
      personName: form.personName,
      personAddress: form.personAddress,
    })
    opening.value = false
    await load()
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (!Object.keys(errors.value).length) failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>
          Trust money
          <span v-if="summary" class="held">{{ formatMoney(summary.held) }} held</span>
        </span>
        <div v-if="canOpen && matter.status !== 'closed' && !opening" class="actions">
          <Button
            label="Open a trust ledger"
            size="small"
            severity="secondary"
            outlined
            @click="startOpen"
          />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <form v-if="opening" class="grid" @submit.prevent="save">
        <label>
          Trust account
          <Select
            v-model="form.trustAccountId"
            :options="accountOptions"
            option-label="label"
            option-value="value"
            placeholder="Add a trust account in Setup first"
            :invalid="!!errors.trustAccountId"
          />
          <small v-if="errors.trustAccountId" class="error">{{ errors.trustAccountId }}</small>
        </label>
        <label>
          Client
          <Select
            v-model="form.clientId"
            :options="clientOptions"
            option-label="label"
            option-value="value"
            show-clear
            placeholder="Someone else"
            @update:model-value="pickClient"
          />
        </label>
        <label>
          Held for
          <InputText v-model="form.personName" :invalid="!!errors.personName" />
          <small v-if="errors.personName" class="error">{{ errors.personName }}</small>
        </label>
        <label>
          Their address
          <InputText v-model="form.personAddress" :invalid="!!errors.personAddress" />
          <small v-if="errors.personAddress" class="error">{{ errors.personAddress }}</small>
        </label>
        <div class="wide row">
          <Button type="submit" label="Open ledger" :loading="busy" />
          <Button label="Cancel" text severity="secondary" @click="opening = false" />
        </div>
      </form>

      <DataTable v-if="summary" :value="summary.ledgers" data-key="id" size="small">
        <template #empty>No trust ledgers on this matter.</template>
        <Column header="Ledger">
          <template #body="{ data }">
            <RouterLink :to="{ name: 'trust-ledger', params: { id: data.id } }">
              {{ data.ledgerNumber }}
            </RouterLink>
          </template>
        </Column>
        <Column field="personName" header="Held for" />
        <Column field="accountName" header="Account" />
        <Column header="Balance">
          <template #body="{ data }">
            <span :class="{ debit: isDebit(data.balance) }">{{ formatMoney(data.balance) }}</span>
          </template>
        </Column>
        <Column header="">
          <template #body="{ data }">
            <Tag v-if="data.status === 'closed'" value="Closed" severity="secondary" />
          </template>
        </Column>
      </DataTable>
    </template>
  </Card>
</template>

<style scoped>
.held {
  font-size: 1rem;
  font-weight: normal;
  color: var(--p-text-muted-color);
}
.row {
  display: flex;
  gap: 0.5rem;
}
.grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.75rem;
  margin-bottom: 1rem;
}
.grid label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.wide {
  grid-column: 1 / -1;
}
.debit {
  color: var(--p-red-500);
  font-weight: 600;
}
.error {
  color: var(--p-red-500);
}
</style>
