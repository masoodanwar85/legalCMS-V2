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

const start = reactive({ templateId: null as number | null, startOn: '' })

const startOne = () =>
  run(async () => {
    if (!start.templateId) return
    await startWorkflow(props.matter.id, start.templateId, start.startOn)
    start.templateId = null
    start.startOn = ''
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
  })

const open = (found: Task) => router.push({ name: 'task', params: { id: found.id } })
</script>

<template>
  <Card>
    <template #title>Tasks</template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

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

      <form
        v-if="canManage && !isClosed && startable.length"
        class="row"
        @submit.prevent="startOne"
      >
        <Select
          v-model="start.templateId"
          :options="startable"
          option-label="label"
          option-value="value"
          placeholder="Start a workflow"
          aria-label="Workflow"
        />
        <InputText
          v-model="start.startOn"
          type="date"
          aria-label="Start on (today if blank)"
          title="Start on (today if blank)"
        />
        <Button
          type="submit"
          label="Start"
          size="small"
          :loading="busy"
          :disabled="!start.templateId"
        />
      </form>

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

      <form v-if="canManage && !isClosed" class="row" @submit.prevent="addTask">
        <InputText v-model="task.title" placeholder="Add a task" aria-label="Task" />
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
          severity="secondary"
          :disabled="!task.title.trim()"
        />
      </form>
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
