<script setup lang="ts">
import { ref } from 'vue'
import Button from 'primevue/button'
import Message from 'primevue/message'
import { messageOf } from '@/modules/admin/errors'

/** What every report has: its title, what it covers, its choices, and the Excel file. */
const props = defineProps<{
  title: string
  covers: string
  /** Why the report could not be shown. */
  failure: string | null
  /** Saves the file of what is on screen. */
  download: () => Promise<void>
  /** Nothing has loaded, or the choices do not make sense yet. */
  notReady?: boolean
}>()

const saving = ref(false)
const downloadFailure = ref<string | null>(null)

async function save() {
  saving.value = true
  downloadFailure.value = null
  try {
    await props.download()
  } catch (e) {
    downloadFailure.value = messageOf(e)
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <div class="page">
    <header class="head">
      <h1>{{ title }}</h1>
      <Button
        label="Download Excel"
        icon="pi pi-file-excel"
        severity="secondary"
        outlined
        :disabled="notReady"
        :loading="saving"
        @click="save"
      />
    </header>
    <p class="hint">{{ covers }}</p>

    <div v-if="$slots.choices" class="choices"><slot name="choices" /></div>

    <Message v-if="failure" severity="error">{{ failure }}</Message>
    <Message v-if="downloadFailure" severity="error">{{ downloadFailure }}</Message>
    <slot />
  </div>
</template>

<style scoped>
.head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 1rem;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.hint {
  margin: 0.5rem 0 1rem;
  color: var(--p-text-muted-color);
}
.choices {
  display: flex;
  flex-wrap: wrap;
  align-items: end;
  gap: 1rem;
  margin-bottom: 1rem;
}
.choices :deep(label) {
  display: grid;
  gap: 0.25rem;
  font-size: 0.875rem;
}
/* Numbers line up on the right, under their headings. */
.page :deep(.num) {
  text-align: right;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
}
.page :deep(th.num .p-datatable-column-header-content) {
  justify-content: flex-end;
}
.page :deep(.p-datatable-tfoot td) {
  font-weight: 600;
}
.page :deep(.p-message) {
  margin-bottom: 1rem;
}
.page :deep(a) {
  color: var(--p-primary-color);
}
</style>
