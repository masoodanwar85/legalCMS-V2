<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import Checkbox from 'primevue/checkbox'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useToast } from 'primevue/usetoast'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import { listStaff, type StaffMember } from '@/modules/admin/api'
import {
  PRIORITIES,
  actOnTask,
  actionsFor,
  addChecklistItem,
  addTaskDependency,
  assignTask,
  dueBadge,
  getTask,
  labelOf,
  listTasks,
  removeChecklistItem,
  removeTaskDependency,
  severityOfStatus,
  tickChecklistItem,
  unassign,
  updateTask,
  type ChecklistItem,
  type Priority,
  type Task,
  type TaskAction,
} from '../api'

/**
 * One task: its details and dates, what it waits for, its checklist, who
 * does it and who approves it, and the actions open to this user.
 */
const props = defineProps<{ id: string }>()

const auth = useAuthStore()
const router = useRouter()
const toast = useToast()

const task = ref<Task | null>(null)
const loading = ref(false)
const failure = ref<string | null>(null)
const actionError = ref<string | null>(null)
const busy = ref(false)

const canManage = computed(() => auth.can('tasks.manage'))
const isOpen = computed(
  () => task.value?.status === 'open' || task.value?.status === 'awaiting_approval',
)
// Details, checklist and dependencies change only while the task is open;
// people can still be added while it waits for approval.
const editable = computed(() => canManage.value && task.value?.status === 'open')
const canStaff = computed(() => canManage.value && isOpen.value)
// Switching approval on or off is for approvers.
const canSetApproval = computed(() => editable.value && auth.can('tasks.approve'))
const actions = computed(() => (task.value ? actionsFor(task.value, auth.can) : []))
const badge = computed(() => (task.value ? dueBadge(task.value) : null))

const staff = ref<StaffMember[]>([])
const siblings = ref<Task[]>([])

const priorityOptions = PRIORITIES.map((p) => ({ label: labelOf(p), value: p }))

const form = reactive({
  title: '',
  description: '',
  priority: 'normal' as Priority,
  dueOn: '',
  remindOn: '',
  escalateOn: '',
  needsApproval: false,
})
const errors = ref<Record<string, string>>({})

function show(found: Task) {
  task.value = found
  Object.assign(form, {
    title: found.title,
    description: found.description,
    priority: found.priority,
    dueOn: found.dueOn,
    remindOn: found.remindOn,
    escalateOn: found.escalateOn,
    needsApproval: found.needsApproval,
  })
  errors.value = {}
}

async function load() {
  loading.value = true
  failure.value = null
  try {
    const found = await getTask(Number(props.id))
    show(found)
    const [staffPage, others] = await Promise.all([
      auth.can('staff.view') ? listStaff(1, 100) : Promise.resolve(null),
      listTasks({ matterId: found.matterId, status: 'all' }, 1, 100),
    ])
    staff.value = (staffPage?.items ?? []).filter((s) => s.status === 'active')
    siblings.value = others.items.filter((t) => t.id !== found.id)
  } catch (e) {
    failure.value = messageOf(e)
    task.value = null
  } finally {
    loading.value = false
  }
}

async function reload() {
  if (task.value) show(await getTask(task.value.id))
}

watch(() => props.id, load, { immediate: true })

async function save() {
  if (!task.value) return
  busy.value = true
  errors.value = {}
  try {
    show(await updateTask(task.value.id, { ...form, version: task.value.version }))
    toast.add({ severity: 'success', summary: 'Task saved', life: 2500 })
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    actionError.value = isStale(e)
      ? 'Someone else changed this task. Reload it to see their changes.'
      : messageOf(e)
  } finally {
    busy.value = false
  }
}

// ---- actions ----------------------------------------------------------------------

const ACTION_LABELS: Record<TaskAction, { label: string; icon: string; severity?: string }> = {
  complete: { label: 'Mark done', icon: 'pi pi-check' },
  approve: { label: 'Approve', icon: 'pi pi-thumbs-up' },
  reject: { label: 'Send back', icon: 'pi pi-undo', severity: 'warn' },
  reopen: { label: 'Reopen', icon: 'pi pi-replay', severity: 'secondary' },
  cancel: { label: 'Cancel task', icon: 'pi pi-times', severity: 'danger' },
}

const note = ref('')

async function act(action: TaskAction) {
  if (!task.value) return
  actionError.value = null
  if (action === 'reject' && !note.value.trim()) {
    actionError.value = 'Say why the task is being sent back.'
    return
  }
  busy.value = true
  try {
    show(await actOnTask(task.value.id, action, task.value.version, note.value.trim()))
    note.value = ''
  } catch (e) {
    actionError.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

// ---- checklist --------------------------------------------------------------------

const newItem = ref('')

async function addItem() {
  if (!task.value || !newItem.value.trim()) return
  actionError.value = null
  try {
    await addChecklistItem(task.value.id, newItem.value.trim())
    newItem.value = ''
    await reload()
  } catch (e) {
    actionError.value = messageOf(e)
  }
}

async function tick(item: ChecklistItem, isDone: boolean) {
  actionError.value = null
  try {
    await tickChecklistItem(item.id, isDone, item.version)
    await reload()
  } catch (e) {
    actionError.value = messageOf(e)
    await reload()
  }
}

async function removeItem(item: ChecklistItem) {
  actionError.value = null
  try {
    await removeChecklistItem(item.id)
    await reload()
  } catch (e) {
    actionError.value = messageOf(e)
  }
}

// ---- dependencies -----------------------------------------------------------------

const waitFor = ref<number | null>(null)
const waitOptions = computed(() =>
  siblings.value
    .filter((t) => !(task.value?.waitsFor ?? []).some((w) => w.taskId === t.id))
    .map((t) => ({ label: t.title, value: t.id })),
)

async function addWait() {
  if (!task.value || !waitFor.value) return
  actionError.value = null
  try {
    show(await addTaskDependency(task.value.id, waitFor.value))
    waitFor.value = null
  } catch (e) {
    actionError.value = messageOf(e)
  }
}

async function removeWait(id: number) {
  actionError.value = null
  try {
    await removeTaskDependency(id)
    await reload()
  } catch (e) {
    actionError.value = messageOf(e)
  }
}

// ---- people -----------------------------------------------------------------------

const person = ref<number | null>(null)
const personRole = ref<'assignee' | 'approver'>('assignee')
const roleOptions = [
  { label: 'Does the task', value: 'assignee' },
  { label: 'Approves it', value: 'approver' },
]
const staffOptions = computed(() => staff.value.map((s) => ({ label: s.displayName, value: s.id })))

async function addPerson() {
  if (!task.value || !person.value) return
  actionError.value = null
  try {
    show(await assignTask(task.value.id, person.value, personRole.value))
    person.value = null
  } catch (e) {
    actionError.value = messageOf(e)
  }
}

async function removePerson(id: number) {
  actionError.value = null
  try {
    await unassign(id)
    await reload()
  } catch (e) {
    actionError.value = messageOf(e)
  }
}
</script>

<template>
  <div class="page">
    <header>
      <div class="head">
        <Button
          icon="pi pi-arrow-left"
          text
          aria-label="Back to tasks"
          @click="router.push({ name: 'tasks' })"
        />
        <h1 v-if="task">{{ task.title }}</h1>
        <Tag v-if="task" :value="labelOf(task.status)" :severity="severityOfStatus[task.status]" />
        <Tag v-if="badge" :value="badge.label" :severity="badge.severity" />
        <Tag v-if="task?.escalatedAt" value="Escalated" severity="danger" />
      </div>
      <div v-if="task" class="hint">
        <RouterLink :to="{ name: 'matter', params: { id: task.matterId } }">
          {{ task.matterNumber || 'Matter' }} {{ task.matterTitle }}
        </RouterLink>
        <span v-if="task.stageName"> · {{ task.stageName }}</span>
      </div>
    </header>

    <Message v-if="failure" severity="error">{{ failure }}</Message>
    <Message v-if="actionError" severity="error" @close="actionError = null">
      {{ actionError }}
    </Message>

    <div v-if="task && !loading" class="layout">
      <div class="main">
        <Card>
          <template #title>Details</template>
          <template #content>
            <form class="grid" @submit.prevent="save">
              <label class="wide">
                Title
                <InputText
                  v-model="form.title"
                  maxlength="255"
                  :disabled="!editable"
                  :invalid="!!errors.title"
                />
                <small v-if="errors.title" class="error">{{ errors.title }}</small>
              </label>
              <label class="wide">
                Description
                <Textarea v-model="form.description" rows="3" auto-resize :disabled="!editable" />
              </label>
              <label>
                Priority
                <Select
                  v-model="form.priority"
                  :options="priorityOptions"
                  option-label="label"
                  option-value="value"
                  :disabled="!editable"
                />
              </label>
              <label>
                Due
                <InputText
                  v-model="form.dueOn"
                  type="date"
                  :disabled="!editable"
                  :invalid="!!errors.dueOn"
                />
                <small v-if="errors.dueOn" class="error">{{ errors.dueOn }}</small>
              </label>
              <label>
                Remind from
                <InputText
                  v-model="form.remindOn"
                  type="date"
                  :disabled="!editable"
                  :invalid="!!errors.remindOn"
                />
                <small v-if="errors.remindOn" class="error">{{ errors.remindOn }}</small>
              </label>
              <label>
                Escalate on
                <InputText
                  v-model="form.escalateOn"
                  type="date"
                  :disabled="!editable"
                  :invalid="!!errors.escalateOn"
                />
                <small v-if="errors.escalateOn" class="error">{{ errors.escalateOn }}</small>
              </label>
              <label class="check wide">
                <Checkbox v-model="form.needsApproval" binary :disabled="!canSetApproval" />
                Needs approval before it counts as done
              </label>
              <div v-if="editable" class="wide">
                <Button type="submit" label="Save" icon="pi pi-save" :loading="busy" />
              </div>
            </form>
            <p class="hint small">
              These are the firm's working dates. Changing them never moves a court or statutory
              deadline.
            </p>
          </template>
        </Card>

        <Card>
          <template #title>Checklist</template>
          <template #content>
            <ul class="list">
              <li v-for="item in task.checklist ?? []" :key="item.id">
                <Checkbox
                  :model-value="item.isDone"
                  binary
                  :disabled="!editable"
                  :aria-label="item.label"
                  @update:model-value="(v: boolean) => tick(item, v)"
                />
                <span :class="{ done: item.isDone }">{{ item.label }}</span>
                <span v-if="item.isDone" class="hint small">{{ item.doneBy }}</span>
                <Button
                  v-if="editable"
                  icon="pi pi-trash"
                  text
                  size="small"
                  severity="secondary"
                  aria-label="Remove item"
                  @click="removeItem(item)"
                />
              </li>
              <li v-if="!(task.checklist ?? []).length" class="hint">No checklist items.</li>
            </ul>
            <form v-if="editable" class="row" @submit.prevent="addItem">
              <InputText v-model="newItem" placeholder="Add an item" aria-label="Checklist item" />
              <Button type="submit" label="Add" size="small" severity="secondary" />
            </form>
          </template>
        </Card>
      </div>

      <aside class="side">
        <Card v-if="actions.length || task.approvalNote">
          <template #title>Actions</template>
          <template #content>
            <Message
              v-if="task.blocked && task.status === 'open'"
              severity="warn"
              :closable="false"
            >
              Waiting for another task to finish.
            </Message>
            <p v-if="task.approvalNote" class="small">
              <strong>Note:</strong> {{ task.approvalNote }}
            </p>
            <Textarea
              v-if="actions.includes('reject') || actions.includes('approve')"
              v-model="note"
              rows="2"
              auto-resize
              placeholder="Note (needed to send back)"
              aria-label="Approval note"
            />
            <div class="buttons">
              <Button
                v-for="action in actions"
                :key="action"
                :label="ACTION_LABELS[action].label"
                :icon="ACTION_LABELS[action].icon"
                :severity="ACTION_LABELS[action].severity"
                size="small"
                :loading="busy"
                @click="act(action)"
              />
            </div>
            <p v-if="task.completedBy" class="hint small">
              Done by {{ task.completedBy }} {{ task.completedAt.slice(0, 10) }}
              <span v-if="task.approvedBy"> · approved by {{ task.approvedBy }}</span>
            </p>
          </template>
        </Card>

        <Card>
          <template #title>People</template>
          <template #content>
            <ul class="list">
              <li v-for="a in task.assignments" :key="a.id">
                <span>{{ a.name }}</span>
                <Tag :value="labelOf(a.role)" severity="secondary" />
                <Button
                  v-if="canStaff"
                  icon="pi pi-times"
                  text
                  size="small"
                  severity="secondary"
                  :aria-label="`Remove ${a.name}`"
                  @click="removePerson(a.id)"
                />
              </li>
              <li v-if="!task.assignments.length" class="hint">Nobody yet.</li>
            </ul>
            <form v-if="canStaff && staffOptions.length" class="stack" @submit.prevent="addPerson">
              <Select
                v-model="person"
                :options="staffOptions"
                option-label="label"
                option-value="value"
                filter
                placeholder="Add a person"
                aria-label="Person"
              />
              <Select
                v-model="personRole"
                :options="roleOptions"
                option-label="label"
                option-value="value"
                aria-label="Role"
              />
              <Button type="submit" label="Add" size="small" severity="secondary" />
            </form>
          </template>
        </Card>

        <Card>
          <template #title>Waits for</template>
          <template #content>
            <ul class="list">
              <li v-for="w in task.waitsFor ?? []" :key="w.id">
                <RouterLink :to="{ name: 'task', params: { id: w.taskId } }">{{
                  w.title
                }}</RouterLink>
                <Tag :value="labelOf(w.status)" :severity="severityOfStatus[w.status]" />
                <Button
                  v-if="editable"
                  icon="pi pi-times"
                  text
                  size="small"
                  severity="secondary"
                  aria-label="Stop waiting"
                  @click="removeWait(w.id)"
                />
              </li>
              <li v-if="!(task.waitsFor ?? []).length" class="hint">Nothing.</li>
            </ul>
            <form v-if="editable && waitOptions.length" class="row" @submit.prevent="addWait">
              <Select
                v-model="waitFor"
                :options="waitOptions"
                option-label="label"
                option-value="value"
                filter
                placeholder="Another task on this matter"
                aria-label="Task to wait for"
              />
              <Button type="submit" label="Add" size="small" severity="secondary" />
            </form>
            <template v-if="(task.neededBy ?? []).length">
              <h3>Needed by</h3>
              <ul class="list">
                <li v-for="n in task.neededBy" :key="n.id">
                  <RouterLink :to="{ name: 'task', params: { id: n.taskId } }">
                    {{ n.title }}
                  </RouterLink>
                  <Tag :value="labelOf(n.status)" :severity="severityOfStatus[n.status]" />
                </li>
              </ul>
            </template>
          </template>
        </Card>
      </aside>
    </div>
  </div>
</template>

<style scoped>
.head {
  display: flex;
  align-items: center;
  gap: 0.5rem;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
}
h3 {
  font-size: 1rem;
  margin: 1rem 0 0.5rem;
}
.hint {
  color: var(--p-text-muted-color);
  margin: 0.25rem 0 1rem;
}
.small {
  font-size: 0.875rem;
}
.layout {
  display: grid;
  grid-template-columns: minmax(0, 2fr) minmax(0, 1fr);
  gap: 1rem;
}
.main,
.side {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}
@media (max-width: 1000px) {
  .layout {
    grid-template-columns: 1fr;
  }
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
.list {
  list-style: none;
  padding: 0;
  margin: 0 0 0.75rem;
}
.list li {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.25rem 0;
}
.done {
  text-decoration: line-through;
  color: var(--p-text-muted-color);
}
.row,
.buttons {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  margin-top: 0.5rem;
}
.stack {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
</style>
