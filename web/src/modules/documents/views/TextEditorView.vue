<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import ToggleSwitch from 'primevue/toggleswitch'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useToast } from 'primevue/usetoast'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import {
  approveClauseVersion,
  approveTemplateVersion,
  approvedOf,
  draftOf,
  getClause,
  getTemplate,
  labelOf,
  listTemplates,
  saveClauseDraft,
  saveTemplateDraft,
  updateClause,
  updateTemplate,
  type Clause,
  type DocumentTemplate,
  type FieldCatalogue,
  type TextVersion,
} from '../api'

/**
 * One template or clause: its details, the draft being written, the
 * approved text in use, and every earlier version. Approving the draft
 * freezes it and retires the version approved before.
 */
const props = defineProps<{ id: string; kind: 'template' | 'clause' }>()

const auth = useAuthStore()
const toast = useToast()

const record = ref<DocumentTemplate | Clause | null>(null)
const fields = ref<FieldCatalogue | null>(null)
const loading = ref(false)
const failure = ref<string | null>(null)
const busy = ref(false)

const canManage = computed(() => auth.can('templates.manage'))
const isTemplate = computed(() => props.kind === 'template')
const versions = computed<TextVersion[]>(() => record.value?.versions ?? [])
const draft = computed(() => draftOf(versions.value))
const approved = computed(() => approvedOf(versions.value))

const details = reactive({ name: '', category: '', isActive: true })
const body = ref('')
const changeNote = ref('')
const errors = ref<Record<string, string>>({})

async function load() {
  loading.value = true
  failure.value = null
  try {
    record.value = isTemplate.value
      ? await getTemplate(Number(props.id))
      : await getClause(Number(props.id))
    fill()
    if (!fields.value) {
      fields.value = (await listTemplates()).fields ?? null
    }
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

watch(() => [props.id, props.kind], load, { immediate: true })

function fill() {
  if (!record.value) return
  Object.assign(details, {
    name: record.value.name,
    category: record.value.category,
    isActive: record.value.isActive,
  })
  body.value = (draftOf(record.value.versions) ?? approvedOf(record.value.versions))?.body ?? ''
  changeNote.value = draftOf(record.value.versions)?.changeNote ?? ''
}

function shown(after: DocumentTemplate | Clause, message: string) {
  record.value = after
  fill()
  toast.add({ severity: 'success', summary: message, life: 3000 })
}

function report(e: unknown) {
  errors.value = fieldErrorsOf(e)
  if (Object.keys(errors.value).length) return
  if (isStale(e)) {
    failure.value = 'Someone else changed this. It has been reloaded.'
    load()
    return
  }
  toast.add({ severity: 'error', summary: messageOf(e), life: 6000 })
}

async function saveDetails() {
  if (!record.value) return
  busy.value = true
  errors.value = {}
  try {
    const changes = { ...details, version: record.value.version }
    shown(
      isTemplate.value
        ? await updateTemplate(record.value.id, changes)
        : await updateClause(record.value.id, changes),
      'Saved',
    )
  } catch (e) {
    report(e)
  } finally {
    busy.value = false
  }
}

async function saveDraft() {
  if (!record.value) return
  busy.value = true
  errors.value = {}
  try {
    const input = {
      body: body.value,
      changeNote: changeNote.value,
      draftVersion: draft.value?.version,
    }
    shown(
      isTemplate.value
        ? await saveTemplateDraft(record.value.id, input)
        : await saveClauseDraft(record.value.id, input),
      'Draft saved',
    )
  } catch (e) {
    report(e)
  } finally {
    busy.value = false
  }
}

async function approveDraft() {
  if (!record.value || !draft.value) return
  busy.value = true
  errors.value = {}
  try {
    shown(
      isTemplate.value
        ? await approveTemplateVersion(record.value.id, draft.value.id, draft.value.version)
        : await approveClauseVersion(record.value.id, draft.value.id, draft.value.version),
      `Version ${draft.value.versionNumber} approved`,
    )
  } catch (e) {
    report(e)
  } finally {
    busy.value = false
  }
}

const unsaved = computed(() => {
  const current = draft.value ?? approved.value
  return (current?.body ?? '') !== body.value
})
</script>

<template>
  <div class="page">
    <Message v-if="failure" severity="error">{{ failure }}</Message>
    <p v-else-if="loading && !record" class="hint">Loading…</p>

    <template v-if="record">
      <div class="head">
        <div>
          <h1>{{ record.name }}</h1>
          <p class="hint">
            <RouterLink :to="{ name: 'document-templates' }">Templates and clauses</RouterLink>
            <template v-if="!isTemplate">
              · used as <code>clause:{{ (record as Clause).clauseKey }}</code></template
            >
          </p>
        </div>
        <div class="tags">
          <Tag
            v-if="approved"
            :value="`Version ${approved.versionNumber} approved`"
            severity="success"
          />
          <Tag v-else value="Not approved" severity="warn" />
          <Tag v-if="!record.isActive" value="Not in use" severity="secondary" />
        </div>
      </div>

      <div class="columns">
        <Card>
          <template #title>{{ draft ? `Draft, version ${draft.versionNumber}` : 'Text' }}</template>
          <template #content>
            <Textarea
              v-model="body"
              rows="18"
              auto-resize
              class="mono full"
              :disabled="!canManage"
              :invalid="!!errors.body"
            />
            <small v-if="errors.body" class="error">{{ errors.body }}</small>
            <template v-if="canManage">
              <InputText
                v-model="changeNote"
                placeholder="What changed (optional)"
                class="full gap"
              />
              <div class="row gap">
                <Button
                  :label="draft ? 'Save draft' : 'Start a new draft'"
                  size="small"
                  :disabled="!unsaved && !!draft"
                  :loading="busy"
                  @click="saveDraft"
                />
                <Button
                  v-if="draft"
                  label="Approve draft"
                  size="small"
                  severity="success"
                  :disabled="unsaved"
                  :loading="busy"
                  @click="approveDraft"
                />
              </div>
              <small v-if="draft && unsaved" class="hint"
                >Save the draft before approving it.</small
              >
            </template>
          </template>
        </Card>

        <div>
          <Card class="block">
            <template #title>Fields you can use</template>
            <template #content>
              <div v-if="fields" class="small">
                <p class="hint">
                  Text: <code v-pre>{{ matter.title }}</code>. Yes/no:
                  <code v-pre>{{#if clients.many}} … {{#else}} … {{/if}}</code
                  >. Lists: <code v-pre>{{#each clients}}{{ item.name }}{{/each}}</code
                  >. Typed when generating: <code v-pre>{{ input.executorName }}</code>.
                  <template v-if="isTemplate"
                    >Clauses: <code v-pre>{{clause:revocation}}</code>.</template
                  >
                  A line starting <code># </code> or <code>## </code> is a heading.
                </p>
                <dl>
                  <template v-for="(label, name) in fields.text" :key="name">
                    <dt>
                      <code>{{ name }}</code>
                    </dt>
                    <dd>{{ label }}</dd>
                  </template>
                  <template v-for="(label, name) in fields.flags" :key="name">
                    <dt>
                      <code>{{ name }}</code>
                    </dt>
                    <dd>{{ label }} (yes/no)</dd>
                  </template>
                  <template v-for="(list, name) in fields.lists" :key="name">
                    <dt>
                      <code>{{ name }}</code>
                    </dt>
                    <dd>{{ list.label }}; item.{{ list.items.join(', item.') }}</dd>
                  </template>
                </dl>
              </div>
            </template>
          </Card>

          <Card class="block">
            <template #title>Details</template>
            <template #content>
              <form class="stack" @submit.prevent="saveDetails">
                <label>
                  Name
                  <InputText
                    v-model="details.name"
                    :disabled="!canManage"
                    :invalid="!!errors.name"
                  />
                  <small v-if="errors.name" class="error">{{ errors.name }}</small>
                </label>
                <label>
                  Category
                  <InputText v-model="details.category" :disabled="!canManage" />
                </label>
                <label class="inline">
                  <ToggleSwitch v-model="details.isActive" :disabled="!canManage" />
                  In use
                </label>
                <Button v-if="canManage" type="submit" label="Save" size="small" :loading="busy" />
              </form>
            </template>
          </Card>

          <Card>
            <template #title>Versions</template>
            <template #content>
              <ul class="versions">
                <li v-for="v in versions" :key="v.id">
                  <strong>Version {{ v.versionNumber }}</strong>
                  <Tag
                    :value="labelOf(v.status)"
                    :severity="
                      v.status === 'approved'
                        ? 'success'
                        : v.status === 'draft'
                          ? 'info'
                          : 'secondary'
                    "
                  />
                  <div class="hint small">
                    {{ v.createdByName }}
                    <template v-if="v.approvedAt">
                      · approved by {{ v.approvedByName }} {{ v.approvedAt.slice(0, 10) }}</template
                    >
                  </div>
                  <div v-if="v.changeNote" class="small">{{ v.changeNote }}</div>
                </li>
              </ul>
            </template>
          </Card>
        </div>
      </div>
    </template>
  </div>
</template>

<style scoped>
.head {
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
  gap: 1rem;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.hint {
  color: var(--p-text-muted-color);
  margin: 0.25rem 0 1rem;
}
.small {
  font-size: 0.875rem;
}
.tags {
  display: flex;
  gap: 0.35rem;
}
.columns {
  display: grid;
  grid-template-columns: minmax(0, 3fr) minmax(18rem, 2fr);
  gap: 1rem;
}
.block {
  margin-bottom: 1rem;
}
.mono {
  font-family: ui-monospace, monospace;
}
.full {
  width: 100%;
}
.gap {
  margin-top: 0.5rem;
}
.row {
  display: flex;
  gap: 0.5rem;
}
.stack {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}
.stack label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.stack label.inline {
  flex-direction: row;
  align-items: center;
  gap: 0.5rem;
}
dl {
  display: grid;
  grid-template-columns: max-content 1fr;
  gap: 0.25rem 0.75rem;
  margin: 0;
}
dd {
  margin: 0;
}
.versions {
  list-style: none;
  padding: 0;
  margin: 0;
}
.versions li {
  padding: 0.35rem 0;
  border-bottom: 1px solid var(--p-content-border-color);
}
.error {
  color: var(--p-red-500);
}
</style>
