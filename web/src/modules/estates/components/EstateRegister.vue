<script setup lang="ts" generic="T extends { id: number }">
import { onMounted, ref, shallowRef } from 'vue'
import DataTable, { type DataTablePageEvent } from 'primevue/datatable'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Message from 'primevue/message'
import { messageOf } from '@/modules/admin/errors'
import type { Filters, Page } from '../api'
import type { Choice } from '../forms'

/** A searchable list of this module, a page at a time. Its columns are the slot. */
const props = defineProps<{
  title: string
  intro: string
  searchFor: string
  source: (filters: Filters, page: number, perPage: number) => Promise<Page<T>>
  statuses?: Choice[]
  /** The status listed first; none lists them all. */
  startStatus?: string
}>()

const rows = shallowRef<T[]>([])
const total = ref(0)
const page = ref(1)
const perPage = ref(25)
const loading = ref(false)
const failure = ref<string | null>(null)
const search = ref('')
const status = ref<string | null>(props.startStatus ?? null)

async function load() {
  loading.value = true
  failure.value = null
  try {
    const found = await props.source(
      { q: search.value.trim(), status: status.value ?? '' },
      page.value,
      perPage.value,
    )
    rows.value = found.items
    total.value = found.meta.total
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

onMounted(load)
defineExpose({ load })
</script>

<template>
  <div class="page">
    <h1>{{ title }}</h1>
    <p class="intro">{{ intro }}</p>

    <form class="filters" @submit.prevent="refilter">
      <InputText v-model="search" :placeholder="searchFor" :aria-label="searchFor" />
      <Select
        v-if="statuses"
        v-model="status"
        :options="statuses"
        option-label="label"
        option-value="value"
        show-clear
        placeholder="Any status"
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
      @page="onPage"
    >
      <template #empty>Nothing found.</template>
      <slot />
    </DataTable>
  </div>
</template>

<style scoped>
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.intro {
  color: var(--p-text-muted-color);
}
.filters {
  display: flex;
  flex-wrap: wrap;
  gap: 0.75rem;
  margin-bottom: 1rem;
}
</style>
