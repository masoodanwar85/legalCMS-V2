<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import Card from 'primevue/card'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import Dialog from 'primevue/dialog'
import InputText from 'primevue/inputtext'
import InputNumber from 'primevue/inputnumber'
import Message from 'primevue/message'
import { useToast } from 'primevue/usetoast'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import { formatNumber, listSequences, updateSequence, type NumberSequence } from '../api'

const auth = useAuthStore()
const toast = useToast()
const canManage = computed(() => auth.can('setup.manage'))

const LABELS: Record<string, string> = {
  matter: 'Matter numbers',
  client: 'Client numbers',
  invoice: 'Invoice numbers',
  credit_note: 'Credit note numbers',
}
const labelOf = (key: string) => LABELS[key] ?? key

const rows = ref<NumberSequence[]>([])
const loading = ref(false)
const failure = ref<string | null>(null)

async function load() {
  loading.value = true
  failure.value = null
  try {
    rows.value = await listSequences()
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

onMounted(load)

// ---- dialog -----------------------------------------------------------------

const dialogOpen = ref(false)
const editing = ref<NumberSequence | null>(null)
const saving = ref(false)
const formError = ref<string | null>(null)
const fieldErrors = ref<Record<string, string>>({})
const showFormError = computed(() => !!formError.value && !Object.keys(fieldErrors.value).length)
const form = reactive({ prefix: '', padding: 5, nextValue: 1 })
const preview = computed(() =>
  formatNumber(form.prefix.trim(), form.padding || 1, form.nextValue || 1),
)

function open(sequence: NumberSequence) {
  editing.value = sequence
  form.prefix = sequence.prefix
  form.padding = sequence.padding
  form.nextValue = sequence.nextValue
  formError.value = null
  fieldErrors.value = {}
  dialogOpen.value = true
}

async function save() {
  if (!editing.value) return
  saving.value = true
  formError.value = null
  fieldErrors.value = {}
  try {
    await updateSequence(editing.value.id, {
      prefix: form.prefix,
      padding: form.padding,
      nextValue: form.nextValue,
      version: editing.value.version,
    })
    toast.add({
      severity: 'success',
      summary: 'Saved',
      detail: labelOf(editing.value.key),
      life: 3000,
    })
    dialogOpen.value = false
    await load()
  } catch (e) {
    if (isStale(e)) {
      // Usually a number was issued while the dialog was open.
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
</script>

<template>
  <div class="page">
    <h1>Numbering</h1>
    <Card>
      <template #content>
        <Message v-if="failure" severity="error">{{ failure }}</Message>
        <DataTable :value="rows" :loading="loading" data-key="id" size="small">
          <Column header="Sequence">
            <template #body="{ data }">{{ labelOf((data as NumberSequence).key) }}</template>
          </Column>
          <Column header="Next number">
            <template #body="{ data }">
              <code>{{
                formatNumber(
                  (data as NumberSequence).prefix,
                  (data as NumberSequence).padding,
                  (data as NumberSequence).nextValue,
                )
              }}</code>
            </template>
          </Column>
          <Column v-if="canManage" header="" class="actions">
            <template #body="{ data }">
              <Button
                icon="pi pi-pencil"
                text
                rounded
                :aria-label="`Edit ${labelOf((data as NumberSequence).key)}`"
                @click="open(data as NumberSequence)"
              />
            </template>
          </Column>
        </DataTable>
      </template>
    </Card>
  </div>

  <Dialog
    v-model:visible="dialogOpen"
    modal
    :header="editing ? labelOf(editing.key) : ''"
    class="form-dialog"
  >
    <form class="form" @submit.prevent="save">
      <Message v-if="showFormError" severity="error">{{ formError }}</Message>

      <label for="seq-prefix">Prefix</label>
      <InputText id="seq-prefix" v-model="form.prefix" :invalid="!!fieldErrors.prefix" />
      <small v-if="fieldErrors.prefix" class="field-error">{{ fieldErrors.prefix }}</small>

      <label for="seq-padding">Digits</label>
      <InputNumber
        v-model="form.padding"
        input-id="seq-padding"
        :min="1"
        :max="12"
        show-buttons
        :invalid="!!fieldErrors.padding"
      />
      <small v-if="fieldErrors.padding" class="field-error">{{ fieldErrors.padding }}</small>

      <label for="seq-next">Next value</label>
      <InputNumber
        v-model="form.nextValue"
        input-id="seq-next"
        :min="editing?.nextValue ?? 1"
        :use-grouping="false"
        :invalid="!!fieldErrors.nextValue"
      />
      <small v-if="fieldErrors.nextValue" class="field-error">{{ fieldErrors.nextValue }}</small>
      <small class="hint">It can only go up, so no number is issued twice.</small>

      <p class="preview">
        Next number: <code>{{ preview }}</code>
      </p>

      <div class="buttons">
        <Button label="Cancel" severity="secondary" text @click="dialogOpen = false" />
        <Button type="submit" label="Save" :loading="saving" />
      </div>
    </form>
  </Dialog>
</template>

<style scoped>
h1 {
  margin: 0 0 1rem;
  font-size: 1.5rem;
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
.hint {
  color: var(--p-text-muted-color);
}
.field-error {
  color: var(--p-red-500);
}
.preview {
  margin: 0.75rem 0 0;
}
.buttons {
  display: flex;
  justify-content: flex-end;
  gap: 0.5rem;
  margin-top: 1rem;
}
</style>
