<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import Dialog from 'primevue/dialog'
import InputText from 'primevue/inputtext'
import InputNumber from 'primevue/inputnumber'
import Password from 'primevue/password'
import Select from 'primevue/select'
import ToggleSwitch from 'primevue/toggleswitch'
import Checkbox from 'primevue/checkbox'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useToast } from 'primevue/usetoast'
import { useConfirm } from 'primevue/useconfirm'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import {
  createAiProvider,
  deleteAiProvider,
  listAiModels,
  listAiProviders,
  providerBadge,
  testAiProvider,
  updateAiProvider,
  type AiProvider,
  type AiProviderKind,
} from '../api'

/**
 * The AI services the firm uses, its own key for each, and the order they
 * are tried in. A key is typed in once and never shown again: the list
 * says only which one is saved (its last four characters).
 */
const toast = useToast()
const confirm = useConfirm()

const providers = ref<AiProvider[]>([])
const kinds = ref<AiProviderKind[]>([])
const loading = ref(false)
const failure = ref<string | null>(null)
const busy = ref<number | null>(null)

const dialogOpen = ref(false)
const editing = ref<AiProvider | null>(null)
const saving = ref(false)
const formError = ref<string | null>(null)
const fieldErrors = ref<Record<string, string>>({})
const models = ref<string[]>([])
const loadingModels = ref(false)
const form = reactive({
  kind: 'openai',
  name: '',
  baseUrl: '',
  apiKey: '',
  removeKey: false,
  model: '',
  priority: 1,
  isEnabled: false,
})

const kind = computed(() => kinds.value.find((k) => k.kind === form.kind))
const modelOptions = computed(() =>
  form.model && !models.value.includes(form.model) ? [form.model, ...models.value] : models.value,
)

async function load() {
  loading.value = true
  failure.value = null
  try {
    const got = await listAiProviders()
    providers.value = got.providers
    kinds.value = got.kinds
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

function open(provider: AiProvider | null) {
  editing.value = provider
  formError.value = null
  fieldErrors.value = {}
  models.value = []
  const next = providers.value.reduce((top, p) => Math.max(top, p.priority), 0) + 1
  Object.assign(form, {
    kind: provider?.kind ?? 'openai',
    name: provider?.name ?? '',
    baseUrl: provider?.baseUrl ?? '',
    apiKey: '',
    removeKey: false,
    model: provider?.model ?? '',
    priority: provider?.priority ?? next,
    isEnabled: provider?.isEnabled ?? false,
  })
  dialogOpen.value = true
}

async function save() {
  saving.value = true
  formError.value = null
  fieldErrors.value = {}
  try {
    const input = {
      name: form.name,
      model: form.model,
      apiKey: form.apiKey,
      priority: form.priority,
      isEnabled: form.isEnabled,
      ...(kind.value?.ownUrl ? { baseUrl: form.baseUrl } : {}),
    }
    if (editing.value) {
      await updateAiProvider(editing.value.id, {
        ...input,
        removeKey: form.removeKey && !form.apiKey.trim() ? true : undefined,
        version: editing.value.version,
      })
    } else {
      await createAiProvider({ ...input, kind: form.kind })
    }
    dialogOpen.value = false
    toast.add({ severity: 'success', summary: 'AI provider saved', detail: form.name, life: 3000 })
    await load()
  } catch (e) {
    if (isStale(e)) {
      dialogOpen.value = false
      toast.add({ severity: 'warn', summary: 'Not saved', detail: messageOf(e), life: 6000 })
      await load()
      return
    }
    fieldErrors.value = fieldErrorsOf(e)
    formError.value = Object.keys(fieldErrors.value).length ? null : messageOf(e)
  } finally {
    saving.value = false
  }
}

async function loadModels() {
  if (!editing.value) return
  loadingModels.value = true
  try {
    models.value = await listAiModels(editing.value.id)
    if (!models.value.length) formError.value = 'The service listed no models. Type the model name instead.'
  } catch (e) {
    formError.value = messageOf(e)
  } finally {
    loadingModels.value = false
  }
}

async function toggle(provider: AiProvider, on: boolean) {
  busy.value = provider.id
  try {
    await updateAiProvider(provider.id, { isEnabled: on, version: provider.version })
  } catch (e) {
    toast.add({ severity: 'error', summary: 'Not changed', detail: messageOf(e), life: 6000 })
  } finally {
    busy.value = null
    await load()
  }
}

async function test(provider: AiProvider) {
  busy.value = provider.id
  try {
    const result = await testAiProvider(provider.id)
    toast.add({
      severity: result.status === 'ok' ? 'success' : 'warn',
      summary: result.status === 'ok' ? 'Connected' : 'Test failed',
      detail: result.message,
      life: 8000,
    })
    await load()
  } catch (e) {
    toast.add({ severity: 'error', summary: 'Not tested', detail: messageOf(e), life: 6000 })
  } finally {
    busy.value = null
  }
}

function askDelete(provider: AiProvider) {
  confirm.require({
    header: 'Remove AI provider',
    message: `Remove “${provider.name}” and its saved key?`,
    icon: 'pi pi-exclamation-triangle',
    rejectProps: { label: 'Cancel', severity: 'secondary', text: true },
    acceptProps: { label: 'Remove', severity: 'danger' },
    accept: async () => {
      try {
        await deleteAiProvider(provider.id)
        toast.add({ severity: 'success', summary: 'Removed', detail: provider.name, life: 3000 })
        await load()
      } catch (e) {
        toast.add({ severity: 'error', summary: 'Not removed', detail: messageOf(e), life: 5000 })
      }
    },
  })
}

onMounted(load)
</script>

<template>
  <div class="page">
    <header class="head">
      <h1>AI providers</h1>
      <Button label="Add provider" icon="pi pi-plus" @click="open(null)" />
    </header>

    <p class="hint">
      The AI services the firm uses, each with the firm's own API key. Only providers that are
      switched on are used, in the order below; if one does not answer, the next is tried. AI
      output is always a draft for a person to check.
    </p>

    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

    <DataTable :value="providers" :loading="loading" data-key="id" size="small">
      <template #empty>No AI providers yet. Add one to use AI features.</template>
      <Column field="priority" header="Order" style="width: 5rem" />
      <Column header="Provider">
        <template #body="{ data }">
          <strong>{{ (data as AiProvider).name }}</strong>
          <div class="muted">{{ (data as AiProvider).kindLabel }}</div>
        </template>
      </Column>
      <Column header="Model">
        <template #body="{ data }">
          <span v-if="(data as AiProvider).model">{{ (data as AiProvider).model }}</span>
          <span v-else class="muted">Not chosen</span>
        </template>
      </Column>
      <Column header="Key">
        <template #body="{ data }">
          <span v-if="(data as AiProvider).hasKey">…{{ (data as AiProvider).keyHint }}</span>
          <span v-else class="muted">None</span>
        </template>
      </Column>
      <Column header="Status">
        <template #body="{ data }">
          <Tag
            :value="providerBadge(data as AiProvider).label"
            :severity="providerBadge(data as AiProvider).severity"
          />
          <div v-if="(data as AiProvider).lastCheckMessage" class="muted small">
            {{ (data as AiProvider).lastCheckMessage }}
          </div>
        </template>
      </Column>
      <Column header="On" style="width: 5rem">
        <template #body="{ data }">
          <ToggleSwitch
            :model-value="(data as AiProvider).isEnabled"
            :disabled="busy === (data as AiProvider).id"
            :aria-label="`Switch ${(data as AiProvider).name} on or off`"
            @update:model-value="(on: boolean) => toggle(data as AiProvider, on)"
          />
        </template>
      </Column>
      <Column style="width: 11rem">
        <template #body="{ data }">
          <Button
            label="Test"
            size="small"
            text
            :loading="busy === (data as AiProvider).id"
            @click="test(data as AiProvider)"
          />
          <Button
            icon="pi pi-pencil"
            text
            rounded
            :aria-label="`Edit ${(data as AiProvider).name}`"
            @click="open(data as AiProvider)"
          />
          <Button
            icon="pi pi-trash"
            text
            rounded
            severity="danger"
            :aria-label="`Remove ${(data as AiProvider).name}`"
            @click="askDelete(data as AiProvider)"
          />
        </template>
      </Column>
    </DataTable>

    <Dialog
      v-model:visible="dialogOpen"
      modal
      :header="editing ? `Edit ${editing.name}` : 'Add AI provider'"
      class="form-dialog"
    >
      <form class="form" @submit.prevent="save">
        <Message v-if="formError" severity="error">{{ formError }}</Message>

        <label for="ai-kind">Service</label>
        <Select
          v-if="!editing"
          v-model="form.kind"
          input-id="ai-kind"
          :options="kinds"
          option-label="label"
          option-value="kind"
          :invalid="!!fieldErrors.kind"
        />
        <span v-else id="ai-kind">{{ editing.kindLabel }}</span>
        <small v-if="fieldErrors.kind" class="field-error">{{ fieldErrors.kind }}</small>

        <label for="ai-name">Name</label>
        <InputText
          id="ai-name"
          v-model="form.name"
          :placeholder="kind?.label"
          :invalid="!!fieldErrors.name"
        />
        <small v-if="fieldErrors.name" class="field-error">{{ fieldErrors.name }}</small>

        <template v-if="kind?.ownUrl">
          <label for="ai-url">Address</label>
          <InputText
            id="ai-url"
            v-model="form.baseUrl"
            placeholder="https://example.com/v1"
            :invalid="!!fieldErrors.baseUrl"
          />
          <small v-if="fieldErrors.baseUrl" class="field-error">{{ fieldErrors.baseUrl }}</small>
        </template>

        <label for="ai-key">API key</label>
        <Password
          v-model="form.apiKey"
          input-id="ai-key"
          :feedback="false"
          toggle-mask
          autocomplete="off"
          :placeholder="editing?.hasKey ? `Saved (…${editing.keyHint}). Leave empty to keep it.` : ''"
          :invalid="!!fieldErrors.apiKey"
          fluid
        />
        <small v-if="fieldErrors.apiKey" class="field-error">{{ fieldErrors.apiKey }}</small>
        <small v-else class="muted">
          Stored encrypted. Nobody can read it back, including you: to change it, paste a new one.
        </small>
        <div v-if="editing?.hasKey && !form.apiKey" class="check">
          <Checkbox v-model="form.removeKey" input-id="ai-remove-key" binary />
          <label for="ai-remove-key">Remove the saved key</label>
        </div>

        <label for="ai-model">Model</label>
        <div class="row">
          <Select
            v-model="form.model"
            input-id="ai-model"
            :options="modelOptions"
            editable
            filter
            placeholder="Type a model name, or load the list"
            :invalid="!!fieldErrors.model"
            class="grow"
          />
          <Button
            v-if="editing && (editing.hasKey || !kind?.keyNeeded)"
            label="Load models"
            severity="secondary"
            :loading="loadingModels"
            @click="loadModels"
          />
        </div>
        <small v-if="fieldErrors.model" class="field-error">{{ fieldErrors.model }}</small>
        <small v-else-if="!editing" class="muted">
          Save the key first; then edit the provider to choose from the models it can use.
        </small>

        <label for="ai-order">Order</label>
        <InputNumber
          v-model="form.priority"
          input-id="ai-order"
          :min="1"
          :max="999"
          :use-grouping="false"
          :invalid="!!fieldErrors.priority"
        />
        <small v-if="fieldErrors.priority" class="field-error">{{ fieldErrors.priority }}</small>

        <div class="check">
          <ToggleSwitch v-model="form.isEnabled" input-id="ai-on" />
          <label for="ai-on">Switched on</label>
        </div>

        <div class="buttons">
          <Button label="Cancel" severity="secondary" text @click="dialogOpen = false" />
          <Button type="submit" :label="editing ? 'Save' : 'Add'" :loading="saving" />
        </div>
      </form>
    </Dialog>
  </div>
</template>

<style scoped>
.head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 0.5rem;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.hint,
.muted {
  color: var(--p-text-muted-color);
}
.small {
  font-size: 0.8rem;
}
.form {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  min-width: min(32rem, 90vw);
}
.form > label {
  font-weight: 500;
  margin-top: 0.5rem;
}
.row,
.check {
  display: flex;
  gap: 0.5rem;
  align-items: center;
}
.grow {
  flex: 1;
}
.field-error {
  color: var(--p-red-500);
}
.buttons {
  display: flex;
  justify-content: flex-end;
  gap: 0.5rem;
  margin-top: 1rem;
}
</style>
