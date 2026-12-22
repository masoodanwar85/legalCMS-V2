<script setup lang="ts">
import { computed, onMounted, reactive, ref, watch } from 'vue'
import DataTable, { type DataTablePageEvent } from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import Dialog from 'primevue/dialog'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Message from 'primevue/message'
import {
  changeChoices,
  getChange,
  listChanges,
  type Change,
  type ChangeChoices,
  type ChangeDetail,
} from '../api'
import { actionLabel, kindLabel, pageOf, shown, telling, words } from '../changes'
import { messageOf } from '../errors'

/** Who changed what, newest first. A row opens to the values before and after. */
const choices = ref<ChangeChoices | null>(null)
const changes = ref<Change[]>([])
const total = ref(0)
const first = ref(0)
const perPage = ref(25)
const loading = ref(false)
const failure = ref<string | null>(null)

const filters = reactive({
  userId: null as number | null,
  resourceType: null as string | null,
  action: null as string | null,
  from: '',
  to: '',
})

const kinds = computed(() =>
  (choices.value?.types ?? [])
    .map((type) => ({ value: type, label: kindLabel(type) }))
    .sort((a, b) => a.label.localeCompare(b.label)),
)
const ACTIONS = ['create', 'update', 'delete'].map((value) => ({
  value,
  label: actionLabel(value),
}))

let latest = 0

async function load() {
  // Whatever is still on its way is for other filters.
  const mine = ++latest
  loading.value = true
  failure.value = null
  try {
    const page = Math.floor(first.value / perPage.value) + 1
    const got = await listChanges(filters, page, perPage.value)
    if (mine !== latest) return
    changes.value = got.items
    total.value = got.meta.total
  } catch (e) {
    if (mine !== latest) return
    changes.value = []
    total.value = 0
    failure.value = messageOf(e)
  } finally {
    if (mine === latest) loading.value = false
  }
}

function onPage(event: DataTablePageEvent) {
  first.value = event.first
  perPage.value = event.rows
  void load()
}

watch(filters, () => {
  first.value = 0
  void load()
})

onMounted(async () => {
  void load()
  try {
    choices.value = await changeChoices()
  } catch (e) {
    failure.value = messageOf(e)
  }
})

/** In the firm's time zone, the one the From and To days are in. */
const when = (at: string) =>
  new Date(at).toLocaleString('en-AU', {
    dateStyle: 'medium',
    timeStyle: 'short',
    timeZone: choices.value?.timezone ?? 'Australia/Sydney',
  })

/** What a row says changed: nothing for a new or deleted record, where it is everything. */
const summary = (change: Change) =>
  change.action === 'update' ? telling(change.changedFields).map(words).join(', ') : ''

// ---- one entry ------------------------------------------------------------

const open = ref(false)
const detail = ref<ChangeDetail | null>(null)
const detailFailure = ref<string | null>(null)

async function show(change: Change) {
  open.value = true
  detail.value = null
  detailFailure.value = null
  try {
    detail.value = await getChange(change.id)
  } catch (e) {
    detailFailure.value = messageOf(e)
  }
}

const rows = computed(() => {
  const entry = detail.value
  if (!entry) return []
  return telling(entry.changedFields)
    .map((field) => ({
      field: words(field),
      before: shown(entry.before[field]),
      after: shown(entry.after[field]),
    }))
    .filter((row) => row.before !== row.after)
})
const link = computed(() =>
  detail.value && detail.value.action !== 'delete'
    ? pageOf(detail.value.resourceType, detail.value.resourceId)
    : null,
)
</script>

<template>
  <div class="page">
    <header class="head">
      <h1>Change log</h1>
      <p>Every change people and integrations have made, newest first. Nobody can edit it.</p>
    </header>

    <Message v-if="choices?.limited" severity="info">
      An ethical wall keeps you out of at least one matter, so changes that may concern it are left
      out.
    </Message>

    <div class="choices">
      <label>
        Who
        <Select
          v-model="filters.userId"
          :options="choices?.people ?? []"
          option-label="name"
          option-value="id"
          placeholder="Anyone"
          aria-label="Who"
          show-clear
          filter
        />
      </label>
      <label>
        Kind of record
        <Select
          v-model="filters.resourceType"
          :options="kinds"
          option-label="label"
          option-value="value"
          placeholder="Any"
          aria-label="Kind of record"
          show-clear
          filter
        />
      </label>
      <label>
        What happened
        <Select
          v-model="filters.action"
          :options="ACTIONS"
          option-label="label"
          option-value="value"
          placeholder="Anything"
          aria-label="What happened"
          show-clear
        />
      </label>
      <label>From<InputText v-model="filters.from" type="date" /></label>
      <label>To<InputText v-model="filters.to" type="date" /></label>
    </div>

    <Message v-if="failure" severity="error">{{ failure }}</Message>

    <DataTable
      :value="changes"
      :loading="loading"
      lazy
      paginator
      :first="first"
      :rows="perPage"
      :total-records="total"
      :rows-per-page-options="[25, 50, 100]"
      data-key="id"
      @page="onPage"
    >
      <template #empty>{{ loading ? 'Loading…' : 'No changes match.' }}</template>
      <Column header="When" class="when">
        <template #body="{ data }">{{ when((data as Change).madeAt) }}</template>
      </Column>
      <Column header="Who">
        <template #body="{ data }">
          {{ (data as Change).userName || 'A deleted user' }}
          <small v-if="(data as Change).tokenName">through {{ (data as Change).tokenName }}</small>
        </template>
      </Column>
      <Column header="What">
        <template #body="{ data }">
          {{ actionLabel((data as Change).action) }}:
          {{ kindLabel((data as Change).resourceType).toLowerCase() }}
          <strong v-if="(data as Change).title">{{ (data as Change).title }}</strong>
        </template>
      </Column>
      <Column header="Fields changed">
        <template #body="{ data }">{{ summary(data as Change) }}</template>
      </Column>
      <Column header="">
        <template #body="{ data }">
          <Button label="Details" size="small" text @click="show(data as Change)" />
        </template>
      </Column>
    </DataTable>

    <Dialog
      v-model:visible="open"
      modal
      :header="
        detail
          ? `${actionLabel(detail.action)}: ${kindLabel(detail.resourceType).toLowerCase()} ${detail.title}`
          : 'Change'
      "
      class="change-dialog"
      :style="{ width: 'min(60rem, 95vw)' }"
    >
      <Message v-if="detailFailure" severity="error">{{ detailFailure }}</Message>
      <template v-if="detail">
        <p>
          {{ detail.userName || 'A deleted user' }}, {{ when(detail.madeAt) }}.
          <RouterLink v-if="link" :to="link">Open the record</RouterLink>
        </p>
        <DataTable :value="rows" size="small">
          <template #empty>No values were recorded for this change.</template>
          <Column field="field" header="Field" />
          <Column header="Before">
            <template #body="{ data }"
              ><span class="value">{{ data.before }}</span></template
            >
          </Column>
          <Column header="After">
            <template #body="{ data }"
              ><span class="value">{{ data.after }}</span></template
            >
          </Column>
        </DataTable>
      </template>
    </Dialog>
  </div>
</template>

<style scoped>
.head h1 {
  margin: 0;
  font-size: 1.5rem;
}
.head p {
  margin: 0.25rem 0 1rem;
  color: var(--p-text-muted-color);
}
.choices {
  display: flex;
  flex-wrap: wrap;
  gap: 0.75rem;
  margin: 1rem 0;
}
.choices label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
  font-size: 0.875rem;
}
small {
  display: block;
  color: var(--p-text-muted-color);
}
.value {
  white-space: pre-line;
  overflow-wrap: anywhere;
}
:deep(.when) {
  white-space: nowrap;
}
</style>
