<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import DataTable, { type DataTablePageEvent, type DataTableRowClickEvent } from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import { listContacts, type ContactSummary } from '../api'

const auth = useAuthStore()
const router = useRouter()
const canCreate = computed(() => auth.can('contacts.manage'))
const canMerge = computed(() => auth.can('contacts.merge'))

const rows = ref<ContactSummary[]>([])
const total = ref(0)
const page = ref(1)
const perPage = ref(25)
const loading = ref(false)
const failure = ref<string | null>(null)

const search = ref('')
const kind = ref('')
const status = ref('active')

const kinds = [
  { label: 'People and organisations', value: '' },
  { label: 'People', value: 'individual' },
  { label: 'Organisations', value: 'organisation' },
]
const statuses = [
  { label: 'Active', value: 'active' },
  { label: 'Archived', value: 'archived' },
  { label: 'All', value: '' },
]

async function load() {
  loading.value = true
  failure.value = null
  try {
    const result = await listContacts(
      { q: search.value.trim(), kind: kind.value, status: status.value },
      page.value,
      perPage.value,
    )
    rows.value = result.items
    total.value = result.meta.total
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

function refilter() {
  page.value = 1
  load()
}

function onPage(event: DataTablePageEvent) {
  page.value = event.page + 1
  perPage.value = event.rows
  load()
}

function open(event: DataTableRowClickEvent) {
  router.push({ name: 'contact', params: { id: (event.data as ContactSummary).id } })
}

onMounted(load)
</script>

<template>
  <div class="page">
    <header class="head">
      <h1>Contacts</h1>
      <div class="actions">
        <Button
          v-if="canMerge"
          label="Find duplicates"
          icon="pi pi-clone"
          severity="secondary"
          text
          @click="router.push({ name: 'contact-duplicates' })"
        />
        <Button
          v-if="canCreate"
          label="New contact"
          icon="pi pi-plus"
          @click="router.push({ name: 'contact-new' })"
        />
      </div>
    </header>

    <form class="filters" @submit.prevent="refilter">
      <InputText
        v-model="search"
        placeholder="Name, former name, email or phone"
        aria-label="Search contacts"
      />
      <Select
        v-model="kind"
        :options="kinds"
        option-label="label"
        option-value="value"
        aria-label="Kind"
        @change="refilter"
      />
      <Select
        v-model="status"
        :options="statuses"
        option-label="label"
        option-value="value"
        aria-label="Status"
        @change="refilter"
      />
      <Button type="submit" label="Search" icon="pi pi-search" severity="secondary" />
    </form>

    <Message v-if="failure" severity="error">{{ failure }}</Message>

    <DataTable
      :value="rows"
      :loading="loading"
      lazy
      paginator
      :rows="perPage"
      :total-records="total"
      :rows-per-page-options="[10, 25, 50]"
      data-key="id"
      row-hover
      class="clickable"
      @page="onPage"
      @row-click="open"
    >
      <Column field="sortName" header="Name" />
      <Column header="Kind">
        <template #body="{ data }">
          <i
            :class="
              (data as ContactSummary).kind === 'individual' ? 'pi pi-user' : 'pi pi-building'
            "
            :aria-label="(data as ContactSummary).kind"
          />
        </template>
      </Column>
      <Column field="primaryEmail" header="Email" />
      <Column field="primaryPhone" header="Phone" />
      <Column header="Client">
        <template #body="{ data }">
          <Tag
            v-if="(data as ContactSummary).client.clientNumber"
            :value="(data as ContactSummary).client.clientNumber"
            :severity="
              (data as ContactSummary).client.status === 'active' ? 'success' : 'secondary'
            "
          />
        </template>
      </Column>
      <template #empty>No contacts found.</template>
    </DataTable>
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
.filters {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  margin-bottom: 1rem;
}
.filters input {
  min-width: 18rem;
}
.clickable :deep(tbody tr) {
  cursor: pointer;
}
</style>
