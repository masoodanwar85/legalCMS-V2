<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useConfirm } from 'primevue/useconfirm'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import type { Matter } from '@/modules/matters/api'
import {
  assigneeNames,
  cancelWorkflow,
  createTask,
  dueBadge,
  labelOf,
  listInstances,
  listTasks,
  listTemplates,
  severityOfStatus,
  startWorkflow,
  type Task,
  type WorkflowInstance,
  type WorkflowTemplate,
} from '../api'

/**
 * The matter's workflows and tasks, on the matter workspace. A workflow
 * started here turns its template's steps into tasks for this matter.
 */
const props = defineProps<{ matter: Matter }>()
const emit = defineEmits<{ changed: [] }>()

const auth = useAuthStore()
const router = useRouter()
const confirm = useConfirm()

const canManage = computed(() => auth.can('tasks.manage'))
const isClosed = computed(() => props.matter.status === 'closed')

const instances = ref<WorkflowInstance[]>([])
const tasks = ref<Task[]>([])
const templates = ref<WorkflowTemplate[]>([])
const showDone = ref(false)
const failure = ref<string | null>(null)
const busy = ref(false)
/** The form that is open. */
const mode = ref<'none' | 'task' | 'workflow'>('none')

// Only active, published workflows for this matter's type (or for any type).
const startable = computed(() =>
  templates.value
    .filter(
      (t) =>
        t.isActive &&
        t.publishedVersionId &&
        (!t.matterTypeId || t.matterTypeId === props.matter.matterTypeId),
    )
    .map((t) => ({ label: t.name, value: t.id })),
)
const teamOptions = computed(() =>
  props.matter.team.map((m) => ({ label: `${m.name} (${labelOf(m.role)})`, value: m.staffId })),
)

async function load() {
  failure.value = null
  try {
    const [found, page, templateList] = await Promise.all([
      listInstances(props.matter.id),
      listTasks({ matterId: props.matter.id, status: showDone.value ? 'all' : 'active' }, 1, 100),
      canManage.value ? listTemplates() : Promise.resolve([]),
    ])
    instances.value = found
    tasks.value = page.items
    templates.value = templateList
  } catch (e) {
    failure.value = messageOf(e)
  }
}

watch(() => props.matter.id, load, { immediate: true })
watch(
  () => props.matter.id,
  () => (mode.value = 'none'),
)
watch(showDone, load)

async function run(work: () => Promise<unknown>) {
  busy.value = true
  failure.value = null
  try {
    await work()
    await load()
    emit('changed')
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

const startForm = reactive({ templateId: null as number | null, startOn: '' })

const startOne = () =>
  run(async () => {
    if (!startForm.templateId) return
    await startWorkflow(props.matter.id, startForm.templateId, startForm.startOn)
    Object.assign(startForm, { templateId: null, startOn: '' })
    mode.value = 'none'
  })

function cancelOne(instance: WorkflowInstance) {
  confirm.require({
    header: 'Cancel workflow',
    message: `Cancel “${instance.templateName}”? Its open tasks are cancelled too.`,
    icon: 'pi pi-exclamation-triangle',
    rejectProps: { label: 'Keep it', severity: 'secondary', text: true },
    acceptProps: { label: 'Cancel workflow', severity: 'danger' },
    accept: () => run(() => cancelWorkflow(instance.id, instance.version)),
  })
}

const task = reactive({ title: '', dueOn: '', assigneeStaffId: null as number | null })

const addTask = () =>
  run(async () => {
    if (!task.title.trim()) return
    await createTask({
      matterId: props.matter.id,
      title: task.title.trim(),
      dueOn: task.dueOn,
      ...(task.assigneeStaffId ? { assigneeStaffId: task.assigneeStaffId } : {}),
    })
    Object.assign(task, { title: '', dueOn: '', assigneeStaffId: null })
    mode.value = 'none'
  })

const open = (found: Task) => router.push({ name: 'task', params: { id: found.id } })

defineExpose({ start: (what: 'task' | 'workflow') => (mode.value = what) })
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Tasks</span>
        <div v-if="canManage && !isClosed && mode === 'none'" class="actions">
          <Button
            v-if="startable.length"
            label="Start a workflow"
            size="small"
            severity="secondary"
            outlined
            @click="mode = 'workflow'"
          />
          <Button label="Add task" size="small" @click="mode = 'task'" />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <form v-if="mode === 'workflow'" class="row" @submit.prevent="startOne">
        <Select
          v-model="startForm.templateId"
          :options="startable"
          option-label="label"
          option-value="value"
          placeholder="Choose a workflow"
          aria-label="Workflow"
        />
        <InputText
          v-model="startForm.startOn"
          type="date"
          aria-label="Start on (today if blank)"
          title="Start on (today if blank)"
        />
        <Button
          type="submit"
          label="Start"
          size="small"
          :loading="busy"
          :disabled="!startForm.templateId"
        />
        <Button label="Cancel" size="small" text severity="secondary" @click="mode = 'none'" />
      </form>
      <form v-if="mode === 'task'" class="row" @submit.prevent="addTask">
        <InputText v-model="task.title" placeholder="What needs doing" aria-label="Task" />
        <InputText v-model="task.dueOn" type="date" aria-label="Due" title="Due" />
        <Select
          v-if="teamOptions.length"
          v-model="task.assigneeStaffId"
          :options="teamOptions"
          option-label="label"
          option-value="value"
          placeholder="Assign to"
          show-clear
          aria-label="Assign to"
        />
        <Button
          type="submit"
          label="Add"
          size="small"
          :loading="busy"
          :disabled="!task.title.trim()"
        />
        <Button label="Cancel" size="small" text severity="secondary" @click="mode = 'none'" />
      </form>

      <ul v-if="instances.length" class="list">
        <li v-for="i in instances" :key="i.id">
          <i class="pi pi-sitemap" aria-hidden="true" />
          <span>
            {{ i.templateName }}
            <span class="hint small">
              v{{ i.versionNumber }} · started {{ i.startedOn }} · {{ i.doneCount }}/{{
                i.taskCount
              }}
              done
            </span>
          </span>
          <Tag
            :value="labelOf(i.status)"
            :severity="i.status === 'active' ? 'info' : 'secondary'"
          />
          <Button
            v-if="canManage && i.status === 'active'"
            icon="pi pi-times"
            text
            size="small"
            severity="secondary"
            aria-label="Cancel workflow"
            @click="cancelOne(i)"
          />
        </li>
      </ul>

      <ul class="list tasks">
        <li v-for="t in tasks" :key="t.id" class="task" @click="open(t)">
          <i
            :class="
              t.status === 'done' ? 'pi pi-check-circle' : t.blocked ? 'pi pi-lock' : 'pi pi-circle'
            "
            aria-hidden="true"
          />
          <span class="title">
            {{ t.title }}
            <span class="hint small">
              {{
                [t.stageName, assigneeNames(t), t.dueOn && `due ${t.dueOn}`]
                  .filter(Boolean)
                  .join(' · ')
              }}
            </span>
          </span>
          <Tag v-if="dueBadge(t)" :value="dueBadge(t)!.label" :severity="dueBadge(t)!.severity" />
          <Tag
            v-if="t.status !== 'open'"
            :value="labelOf(t.status)"
            :severity="severityOfStatus[t.status]"
          />
        </li>
        <li v-if="!tasks.length" class="hint">No tasks.</li>
      </ul>
      <Button
        :label="showDone ? 'Hide finished tasks' : 'Show finished tasks'"
        text
        size="small"
        @click="showDone = !showDone"
      />
    </template>
  </Card>
</template>

<style scoped>
.hint {
  color: var(--p-text-muted-color);
}
.small {
  font-size: 0.875rem;
}
.list {
  list-style: none;
  padding: 0;
  margin: 0 0 0.75rem;
}
.list li {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.35rem 0;
}
.tasks li.task {
  cursor: pointer;
  border-bottom: 1px solid var(--p-content-border-color);
}
.tasks li.task:hover {
  background: var(--p-content-hover-background);
}
.title {
  flex: 1;
  display: flex;
  flex-direction: column;
}
.row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
  margin: 0.5rem 0;
}
</style>
