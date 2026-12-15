<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import MultiSelect from 'primevue/multiselect'
import Checkbox from 'primevue/checkbox'
import Dialog from 'primevue/dialog'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useConfirm } from 'primevue/useconfirm'
import { useToast } from 'primevue/usetoast'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import { listClassification, type ClassificationRecord } from '@/modules/setup/api'
import { TEAM_ROLES, listSetup, type CustomField } from '@/modules/matters/api'
import {
  addStepDependency,
  createStage,
  createStep,
  deleteDraft,
  deleteStage,
  deleteStep,
  deleteTemplate,
  describeTiming,
  getTemplate,
  getVersion,
  labelOf,
  newDraft,
  publishVersion,
  removeStepDependency,
  stepsByStage,
  updateStep,
  updateTemplate,
  type StepInput,
  type WorkflowStep,
  type WorkflowTemplate,
  type WorkflowVersion,
} from '../api'

/**
 * One workflow template and its versions. Only a draft can be changed;
 * publishing it replaces the version that new workflows start from.
 * Workflows already running keep the version they started with.
 */
const props = defineProps<{ id: string }>()

const auth = useAuthStore()
const router = useRouter()
const toast = useToast()
const confirm = useConfirm()

const canManage = computed(() => auth.can('workflow.manage'))

const template = ref<WorkflowTemplate | null>(null)
const version = ref<WorkflowVersion | null>(null)
const versionId = ref<number | null>(null)
const types = ref<ClassificationRecord[]>([])
const fields = ref<CustomField[]>([])
const loading = ref(false)
const failure = ref<string | null>(null)
const busy = ref(false)

const isDraft = computed(() => version.value?.status === 'draft')
const editable = computed(() => canManage.value && isDraft.value)
const groups = computed(() => (version.value ? stepsByStage(version.value) : []))
const titleOf = (id: number) => version.value?.steps.find((s) => s.id === id)?.title ?? ''

const typeOptions = computed(() => [
  { label: 'Any matter type', value: 0 },
  ...types.value.map((t) => ({ label: t.name, value: t.id })),
])
const versionOptions = computed(() =>
  (template.value?.versions ?? []).map((v) => ({
    label: `Version ${v.versionNumber} (${labelOf(v.status)})`,
    value: v.id,
  })),
)
const roleOptions = [
  { label: 'Nobody (assign by hand)', value: '' },
  ...TEAM_ROLES.map((r) => ({ label: `The matter's ${labelOf(r).toLowerCase()}`, value: r })),
]
const fieldOptions = computed(() => [
  { label: 'Always', value: '' },
  ...fields.value.map((f) => ({ label: `When ${f.label} is…`, value: f.fieldKey })),
])

const details = reactive({ name: '', description: '', matterTypeId: 0, isActive: true })
const detailErrors = ref<Record<string, string>>({})

function showTemplate(found: WorkflowTemplate) {
  template.value = found
  Object.assign(details, {
    name: found.name,
    description: found.description,
    matterTypeId: found.matterTypeId || 0,
    isActive: found.isActive,
  })
}

async function loadVersion(id: number | null) {
  versionId.value = id
  version.value = id ? await getVersion(id) : null
}

async function load() {
  loading.value = true
  failure.value = null
  try {
    const found = await getTemplate(Number(props.id))
    showTemplate(found)
    const [typeList, fieldList] = await Promise.all([
      auth.can('setup.view') ? listClassification('matter-types') : Promise.resolve([]),
      auth.can('setup.view') ? listSetup<CustomField>('matter-custom-fields') : Promise.resolve([]),
    ])
    types.value = typeList
    fields.value = fieldList
    await loadVersion(Number(found.draftVersionId || found.publishedVersionId) || null)
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

watch(() => props.id, load, { immediate: true })

async function refresh(keepVersion = true) {
  if (!template.value) return
  const found = await getTemplate(template.value.id)
  showTemplate(found)
  const wanted = keepVersion ? versionId.value : null
  await loadVersion(wanted || Number(found.draftVersionId || found.publishedVersionId) || null)
}

async function run(work: () => Promise<unknown>, done?: string) {
  busy.value = true
  failure.value = null
  try {
    await work()
    if (done) toast.add({ severity: 'success', summary: done, life: 2500 })
  } catch (e) {
    failure.value = isStale(e)
      ? 'Someone else changed this workflow. Reload it to see their changes.'
      : messageOf(e)
  } finally {
    busy.value = false
  }
}

// ---- the template ------------------------------------------------------------------

async function saveDetails() {
  if (!template.value) return
  detailErrors.value = {}
  busy.value = true
  failure.value = null
  try {
    await updateTemplate(template.value.id, { ...details, version: template.value.version })
    await refresh()
    toast.add({ severity: 'success', summary: 'Workflow saved', life: 2500 })
  } catch (e) {
    detailErrors.value = fieldErrorsOf(e)
    failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

function removeTemplate() {
  if (!template.value) return
  const doomed = template.value
  confirm.require({
    header: 'Delete workflow',
    message: `Delete “${doomed.name}”? A workflow that has been used can only be switched off.`,
    icon: 'pi pi-exclamation-triangle',
    rejectProps: { label: 'Cancel', severity: 'secondary', text: true },
    acceptProps: { label: 'Delete', severity: 'danger' },
    accept: () =>
      run(async () => {
        await deleteTemplate(doomed.id)
        router.push({ name: 'setup-workflows' })
      }, 'Workflow deleted'),
  })
}

// ---- versions ----------------------------------------------------------------------

const startDraft = () =>
  run(async () => {
    if (!template.value) return
    const draft = await newDraft(template.value.id)
    await refresh(false)
    await loadVersion(draft.id)
  }, 'Draft started')

const publish = () =>
  run(async () => {
    if (!version.value) return
    await publishVersion(version.value.id, version.value.version)
    await refresh()
  }, 'Published')

function discardDraft() {
  if (!version.value) return
  const draft = version.value
  confirm.require({
    header: 'Discard draft',
    message: `Discard the changes in version ${draft.versionNumber}?`,
    icon: 'pi pi-exclamation-triangle',
    rejectProps: { label: 'Keep it', severity: 'secondary', text: true },
    acceptProps: { label: 'Discard', severity: 'danger' },
    accept: () =>
      run(async () => {
        await deleteDraft(draft.id)
        await refresh(false)
      }, 'Draft discarded'),
  })
}

// ---- stages ------------------------------------------------------------------------

const newStage = ref('')

const addStage = () =>
  run(async () => {
    if (!version.value || !newStage.value.trim()) return
    await createStage(version.value.id, newStage.value.trim(), version.value.stages.length + 1)
    newStage.value = ''
    await loadVersion(version.value.id)
  })

const removeStage = (id: number) =>
  run(async () => {
    await deleteStage(id)
    if (version.value) await loadVersion(version.value.id)
  })

// ---- steps -------------------------------------------------------------------------

const editing = ref(false)
const editingStep = ref<WorkflowStep | null>(null)
const stepErrors = ref<Record<string, string>>({})
const step = reactive({
  title: '',
  description: '',
  stageId: 0,
  dueOffsetDays: '',
  remindBeforeDays: '',
  escalateAfterDays: '',
  assignRole: '',
  needsApproval: false,
  conditionFieldKey: '',
  conditionValue: '',
  checklist: '',
  sortOrder: '0',
  dependsOn: [] as number[],
})

const stageOptions = computed(() => [
  { label: 'No stage', value: 0 },
  ...(version.value?.stages ?? []).map((s) => ({ label: s.name, value: s.id })),
])
const dependOptions = computed(() =>
  (version.value?.steps ?? [])
    .filter((s) => s.id !== editingStep.value?.id)
    .map((s) => ({ label: s.title, value: s.id })),
)

const asText = (value: number | '') => (value === '' ? '' : String(value))

function openStep(found: WorkflowStep | null, stageId = 0) {
  editingStep.value = found
  stepErrors.value = {}
  Object.assign(step, {
    title: found?.title ?? '',
    description: found?.description ?? '',
    stageId: found ? found.stageId || 0 : stageId,
    dueOffsetDays: found ? asText(found.dueOffsetDays) : '',
    remindBeforeDays: found ? asText(found.remindBeforeDays) : '',
    escalateAfterDays: found ? asText(found.escalateAfterDays) : '',
    assignRole: found?.assignRole ?? '',
    needsApproval: found?.needsApproval ?? false,
    conditionFieldKey: found?.conditionFieldKey ?? '',
    conditionValue: found?.conditionValue ?? '',
    checklist: (found?.checklist ?? []).join('\n'),
    sortOrder: String(found?.sortOrder ?? (version.value?.steps.length ?? 0) + 1),
    dependsOn: [...(found?.dependsOn ?? [])],
  })
  editing.value = true
}

async function saveStep() {
  if (!version.value) return
  const current = version.value
  const input: StepInput = {
    title: step.title.trim(),
    description: step.description,
    stageId: step.stageId || '',
    dueOffsetDays: step.dueOffsetDays === '' ? '' : Number(step.dueOffsetDays),
    remindBeforeDays: step.remindBeforeDays === '' ? '' : Number(step.remindBeforeDays),
    escalateAfterDays: step.escalateAfterDays === '' ? '' : Number(step.escalateAfterDays),
    assignRole: step.assignRole as StepInput['assignRole'],
    needsApproval: step.needsApproval,
    conditionFieldKey: step.conditionFieldKey,
    conditionValue: step.conditionFieldKey ? step.conditionValue : '',
    checklist: step.checklist
      .split('\n')
      .map((line) => line.trim())
      .filter(Boolean),
    sortOrder: Number(step.sortOrder) || 0,
  }
  busy.value = true
  stepErrors.value = {}
  try {
    const saved = editingStep.value
      ? await updateStep(editingStep.value.id, { ...input, version: editingStep.value.version })
      : await createStep(current.id, input)
    // Dependencies are rows of their own: add the new ones, drop the old.
    const had = editingStep.value?.dependsOn ?? []
    for (const id of step.dependsOn.filter((d) => !had.includes(d))) {
      await addStepDependency(saved.id, id)
    }
    for (const id of had.filter((d) => !step.dependsOn.includes(d))) {
      const edge = current.dependencies.find(
        (e) => e.stepId === saved.id && e.dependsOnStepId === id,
      )
      if (edge) await removeStepDependency(edge.id)
    }
    editing.value = false
    await loadVersion(current.id)
  } catch (e) {
    stepErrors.value = fieldErrorsOf(e)
    stepErrors.value.form = messageOf(e)
    await loadVersion(current.id)
  } finally {
    busy.value = false
  }
}

function removeStep(found: WorkflowStep) {
  confirm.require({
    header: 'Remove step',
    message: `Remove “${found.title}” from this draft?`,
    icon: 'pi pi-exclamation-triangle',
    rejectProps: { label: 'Cancel', severity: 'secondary', text: true },
    acceptProps: { label: 'Remove', severity: 'danger' },
    accept: () =>
      run(async () => {
        await deleteStep(found.id)
        if (version.value) await loadVersion(version.value.id)
      }),
  })
}
</script>

<template>
  <div class="page">
    <header class="head">
      <Button
        icon="pi pi-arrow-left"
        text
        aria-label="Back to workflows"
        @click="router.push({ name: 'setup-workflows' })"
      />
      <h1 v-if="template">{{ template.name }}</h1>
      <Tag v-if="template && !template.isActive" value="Switched off" severity="secondary" />
    </header>

    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

    <template v-if="template && !loading">
      <Card>
        <template #title>Details</template>
        <template #content>
          <form class="grid" @submit.prevent="saveDetails">
            <label>
              Name
              <InputText
                v-model="details.name"
                maxlength="150"
                :disabled="!canManage"
                :invalid="!!detailErrors.name"
              />
              <small v-if="detailErrors.name" class="error">{{ detailErrors.name }}</small>
            </label>
            <label v-if="types.length">
              For
              <Select
                v-model="details.matterTypeId"
                :options="typeOptions"
                option-label="label"
                option-value="value"
                :disabled="!canManage"
              />
            </label>
            <label class="wide">
              Description
              <Textarea v-model="details.description" rows="2" auto-resize :disabled="!canManage" />
            </label>
            <label class="check">
              <Checkbox v-model="details.isActive" binary :disabled="!canManage" />
              Can be started on matters
            </label>
            <div v-if="canManage" class="buttons wide">
              <Button type="submit" label="Save" icon="pi pi-save" :loading="busy" />
              <Button
                label="Delete"
                icon="pi pi-trash"
                severity="danger"
                text
                @click="removeTemplate"
              />
            </div>
          </form>
        </template>
      </Card>

      <Card class="version">
        <template #title>
          <div class="version-head">
            <span>Steps</span>
            <Select
              v-if="versionOptions.length > 1"
              :model-value="versionId"
              :options="versionOptions"
              option-label="label"
              option-value="value"
              aria-label="Version"
              @update:model-value="(id: number) => run(() => loadVersion(id))"
            />
            <Tag
              v-else-if="version"
              :value="`Version ${version.versionNumber} (${labelOf(version.status)})`"
              severity="secondary"
            />
          </div>
        </template>
        <template #content>
          <div v-if="canManage && version" class="buttons">
            <template v-if="isDraft">
              <Button
                label="Publish"
                icon="pi pi-send"
                :loading="busy"
                :disabled="!version.steps.length"
                @click="publish"
              />
              <Button
                v-if="template.publishedVersionId"
                label="Discard draft"
                severity="secondary"
                text
                @click="discardDraft"
              />
            </template>
            <Button
              v-else-if="!template.draftVersionId"
              label="Change steps"
              icon="pi pi-pencil"
              severity="secondary"
              :loading="busy"
              @click="startDraft"
            />
          </div>
          <p v-if="version && !isDraft" class="hint">
            A published version cannot be changed. Changing the steps starts a new draft; workflows
            already running keep the version they started with.
          </p>

          <section v-for="group in groups" :key="group.stage?.id ?? 0" class="stage">
            <h3>
              {{ group.stage?.name ?? 'No stage' }}
              <Button
                v-if="editable && group.stage && !group.steps.length"
                icon="pi pi-times"
                text
                size="small"
                severity="secondary"
                aria-label="Remove stage"
                @click="removeStage(group.stage.id)"
              />
            </h3>
            <ul class="steps">
              <li v-for="s in group.steps" :key="s.id">
                <div class="step-main">
                  <strong>{{ s.title }}</strong>
                  <span class="hint small">{{ describeTiming(s) }}</span>
                  <div class="tags">
                    <Tag
                      v-if="s.assignRole"
                      :value="`To ${labelOf(s.assignRole).toLowerCase()}`"
                      severity="secondary"
                    />
                    <Tag v-if="s.needsApproval" value="Needs approval" severity="warn" />
                    <Tag
                      v-if="s.conditionFieldKey"
                      :value="`Only when ${s.conditionFieldKey} = ${s.conditionValue}`"
                      severity="info"
                    />
                    <Tag
                      v-if="s.checklist.length"
                      :value="`${s.checklist.length} checklist items`"
                      severity="secondary"
                    />
                  </div>
                  <span v-if="s.dependsOn.length" class="hint small">
                    After: {{ s.dependsOn.map(titleOf).join(', ') }}
                  </span>
                </div>
                <div v-if="editable" class="step-actions">
                  <Button
                    icon="pi pi-pencil"
                    text
                    size="small"
                    aria-label="Edit step"
                    @click="openStep(s)"
                  />
                  <Button
                    icon="pi pi-trash"
                    text
                    size="small"
                    severity="secondary"
                    aria-label="Remove step"
                    @click="removeStep(s)"
                  />
                </div>
              </li>
            </ul>
            <Button
              v-if="editable"
              label="Add step"
              icon="pi pi-plus"
              text
              size="small"
              @click="openStep(null, group.stage?.id ?? 0)"
            />
          </section>

          <Button
            v-if="editable && !groups.length"
            label="Add step"
            icon="pi pi-plus"
            text
            @click="openStep(null)"
          />

          <form v-if="editable" class="row" @submit.prevent="addStage">
            <InputText v-model="newStage" placeholder="New stage" aria-label="Stage name" />
            <Button
              type="submit"
              label="Add stage"
              size="small"
              severity="secondary"
              :disabled="!newStage.trim()"
            />
          </form>
        </template>
      </Card>
    </template>

    <Dialog
      v-model:visible="editing"
      modal
      :header="editingStep ? 'Edit step' : 'New step'"
      :style="{ width: '44rem' }"
    >
      <form class="grid" @submit.prevent="saveStep">
        <Message v-if="stepErrors.form" severity="error" class="wide">{{
          stepErrors.form
        }}</Message>
        <label class="wide">
          Title
          <InputText v-model="step.title" maxlength="255" :invalid="!!stepErrors.title" />
          <small v-if="stepErrors.title" class="error">{{ stepErrors.title }}</small>
        </label>
        <label class="wide">
          What to do
          <Textarea v-model="step.description" rows="2" auto-resize />
        </label>
        <label>
          Stage
          <Select
            v-model="step.stageId"
            :options="stageOptions"
            option-label="label"
            option-value="value"
          />
        </label>
        <label>
          Assign to
          <Select
            v-model="step.assignRole"
            :options="roleOptions"
            option-label="label"
            option-value="value"
          />
        </label>
        <label>
          Due (days after start)
          <InputText
            v-model="step.dueOffsetDays"
            type="number"
            placeholder="No due date"
            :invalid="!!stepErrors.dueOffsetDays"
          />
          <small v-if="stepErrors.dueOffsetDays" class="error">{{
            stepErrors.dueOffsetDays
          }}</small>
        </label>
        <label>
          Remind (days before due)
          <InputText
            v-model="step.remindBeforeDays"
            type="number"
            min="0"
            :disabled="step.dueOffsetDays === ''"
            :invalid="!!stepErrors.remindBeforeDays"
          />
          <small v-if="stepErrors.remindBeforeDays" class="error">
            {{ stepErrors.remindBeforeDays }}
          </small>
        </label>
        <label>
          Escalate (days after due)
          <InputText
            v-model="step.escalateAfterDays"
            type="number"
            min="0"
            :disabled="step.dueOffsetDays === ''"
            :invalid="!!stepErrors.escalateAfterDays"
          />
          <small v-if="stepErrors.escalateAfterDays" class="error">
            {{ stepErrors.escalateAfterDays }}
          </small>
        </label>
        <label>
          Order
          <InputText v-model="step.sortOrder" type="number" />
        </label>
        <label>
          Include
          <Select
            v-model="step.conditionFieldKey"
            :options="fieldOptions"
            option-label="label"
            option-value="value"
            :invalid="!!stepErrors.conditionFieldKey"
          />
        </label>
        <label v-if="step.conditionFieldKey">
          Value
          <InputText v-model="step.conditionValue" maxlength="255" />
        </label>
        <label class="wide">
          After these steps
          <MultiSelect
            v-model="step.dependsOn"
            :options="dependOptions"
            option-label="label"
            option-value="value"
            placeholder="Can start straight away"
            display="chip"
            :invalid="!!stepErrors.dependsOnStepId"
          />
          <small v-if="stepErrors.dependsOnStepId" class="error">
            {{ stepErrors.dependsOnStepId }}
          </small>
        </label>
        <label class="wide">
          Checklist (one item per line)
          <Textarea v-model="step.checklist" rows="3" auto-resize />
        </label>
        <label class="check wide">
          <Checkbox v-model="step.needsApproval" binary />
          Someone else must approve the task before it counts as done
        </label>
        <div class="buttons wide">
          <Button type="submit" label="Save step" :loading="busy" :disabled="!step.title.trim()" />
          <Button label="Cancel" severity="secondary" text @click="editing = false" />
        </div>
      </form>
    </Dialog>
  </div>
</template>

<style scoped>
.head {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  margin-bottom: 1rem;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
}
h3 {
  display: flex;
  align-items: center;
  gap: 0.25rem;
  font-size: 1rem;
  margin: 1rem 0 0.5rem;
}
.hint {
  color: var(--p-text-muted-color);
}
.small {
  font-size: 0.875rem;
}
.version {
  margin-top: 1rem;
}
.version-head {
  display: flex;
  align-items: center;
  gap: 0.75rem;
}
.grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 0.75rem;
}
.grid label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.grid .wide {
  grid-column: 1 / -1;
}
.grid label.check {
  flex-direction: row;
  align-items: center;
  gap: 0.5rem;
}
.error {
  color: var(--p-red-500);
}
.buttons,
.row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
  margin-top: 0.5rem;
}
.steps {
  list-style: none;
  padding: 0;
  margin: 0;
}
.steps li {
  display: flex;
  justify-content: space-between;
  gap: 1rem;
  padding: 0.5rem 0;
  border-bottom: 1px solid var(--p-content-border-color);
}
.step-main {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.tags {
  display: flex;
  flex-wrap: wrap;
  gap: 0.25rem;
}
.step-actions {
  display: flex;
  align-items: flex-start;
}
</style>
