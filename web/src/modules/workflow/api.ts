import { api } from '@/api/client'
import type { PageMeta } from '@/api/types'
import type { TeamRole } from '@/modules/matters/api'

/**
 * Workflow templates and their versions, workflows started on matters, and
 * tasks with their assignees, dependencies and checklists.
 */

// ---- templates and versions --------------------------------------------------------

export type VersionStatus = 'draft' | 'published' | 'retired'

export interface VersionSummary {
  id: number
  versionNumber: number
  status: VersionStatus
  publishedAt: string
  publishedBy: string
}

export interface WorkflowTemplate {
  id: number
  name: string
  description: string
  matterTypeId: number | ''
  matterTypeName: string
  isActive: boolean
  publishedVersionId: number | ''
  draftVersionId: number | ''
  version: number
  /** On GET /workflow-templates/:id only. */
  versions?: VersionSummary[]
}

export interface WorkflowStage {
  id: number
  workflowVersionId: number
  name: string
  sortOrder: number
  version: number
}

export interface WorkflowStep {
  id: number
  workflowVersionId: number
  stageId: number | ''
  title: string
  description: string
  dueOffsetDays: number | ''
  remindBeforeDays: number | ''
  escalateAfterDays: number | ''
  assignRole: TeamRole | ''
  needsApproval: boolean
  conditionFieldKey: string
  conditionValue: string
  checklist: string[]
  sortOrder: number
  dependsOn: number[]
  version: number
}

export interface WorkflowVersion extends VersionSummary {
  templateId: number
  notes: string
  version: number
  stages: WorkflowStage[]
  steps: WorkflowStep[]
  dependencies: { id: number; stepId: number; dependsOnStepId: number }[]
}

export type StepInput = Partial<Omit<WorkflowStep, 'id' | 'dependsOn' | 'version'>> & {
  version?: number
}

export const listTemplates = async () =>
  (await api.get<WorkflowTemplate[]>('/workflow-templates')).data
export const getTemplate = async (id: number) =>
  (await api.get<WorkflowTemplate>(`/workflow-templates/${id}`)).data
export const createTemplate = async (input: {
  name: string
  description?: string
  matterTypeId?: number
}) => (await api.post<WorkflowTemplate>('/workflow-templates', input)).data
export const updateTemplate = async (
  id: number,
  input: Partial<Pick<WorkflowTemplate, 'name' | 'description' | 'isActive'>> & {
    matterTypeId?: number
    version?: number
  },
) => (await api.patch<WorkflowTemplate>(`/workflow-templates/${id}`, input)).data
export const deleteTemplate = async (id: number) => {
  await api.delete<null>(`/workflow-templates/${id}`)
}

export const getVersion = async (id: number) =>
  (await api.get<WorkflowVersion>(`/workflow-versions/${id}`)).data
export const newDraft = async (templateId: number) =>
  (await api.post<WorkflowVersion>('/workflow-versions', { templateId })).data
export const publishVersion = async (id: number, version: number) =>
  (await api.post<WorkflowVersion>(`/workflow-versions/${id}/publish`, { version })).data
export const deleteDraft = async (id: number) => {
  await api.delete<null>(`/workflow-versions/${id}`)
}

export const createStage = async (workflowVersionId: number, name: string, sortOrder = 0) =>
  (await api.post<WorkflowStage>('/workflow-stages', { workflowVersionId, name, sortOrder })).data
export const deleteStage = async (id: number) => {
  await api.delete<null>(`/workflow-stages/${id}`)
}

export const createStep = async (workflowVersionId: number, input: StepInput) =>
  (await api.post<WorkflowStep>('/workflow-steps', { ...input, workflowVersionId })).data
export const updateStep = async (id: number, input: StepInput) =>
  (await api.patch<WorkflowStep>(`/workflow-steps/${id}`, input)).data
export const deleteStep = async (id: number) => {
  await api.delete<null>(`/workflow-steps/${id}`)
}

export const addStepDependency = async (stepId: number, dependsOnStepId: number) =>
  (await api.post<WorkflowVersion>('/workflow-dependencies', { stepId, dependsOnStepId })).data
export const removeStepDependency = async (id: number) => {
  await api.delete<null>(`/workflow-dependencies/${id}`)
}

// ---- workflows on matters ------------------------------------------------------------

export type InstanceStatus = 'active' | 'completed' | 'cancelled'

export interface WorkflowInstance {
  id: number
  matterId: number
  workflowVersionId: number
  templateId: number | ''
  templateName: string
  versionNumber: number | ''
  status: InstanceStatus
  startedOn: string
  startedBy: string
  finishedAt: string
  taskCount: number
  doneCount: number
  version: number
}

export const listInstances = async (matterId: number) =>
  (await api.get<WorkflowInstance[]>(`/workflow-instances?matterId=${matterId}`)).data
export const startWorkflow = async (matterId: number, templateId: number, startOn = '') =>
  (await api.post<WorkflowInstance>('/workflow-instances', { matterId, templateId, startOn })).data
export const cancelWorkflow = async (id: number, version: number) =>
  (await api.post<WorkflowInstance>(`/workflow-instances/${id}/cancel`, { version })).data

// ---- tasks -------------------------------------------------------------------------

export type TaskStatus = 'open' | 'awaiting_approval' | 'done' | 'cancelled'
export type Priority = 'low' | 'normal' | 'high'
export type DueState = 'overdue' | 'today' | 'reminder' | 'upcoming' | 'none' | 'finished'
export type AssignmentRole = 'assignee' | 'approver' | 'escalation'
export type TaskAction = 'complete' | 'approve' | 'reject' | 'reopen' | 'cancel'

export const PRIORITIES: Priority[] = ['low', 'normal', 'high']

export interface Assignment {
  id: number
  taskId: number
  staffId: number
  role: AssignmentRole
  name: string
  userId: number | ''
}

export interface ChecklistItem {
  id: number
  taskId: number
  label: string
  isDone: boolean
  doneAt: string
  doneBy: string
  sortOrder: number
  version: number
}

export interface TaskLink {
  /** The dependency row's id, for removing it. */
  id: number
  taskId: number
  title: string
  status: TaskStatus
}

export interface Task {
  id: number
  matterId: number
  matterNumber?: string
  matterTitle?: string
  workflowInstanceId: number | ''
  stageName: string
  title: string
  description: string
  status: TaskStatus
  priority: Priority
  dueOn: string
  remindOn: string
  escalateOn: string
  escalatedAt: string
  needsApproval: boolean
  completedAt: string
  completedBy: string
  approvedBy: string
  approvalNote: string
  sortOrder: number
  version: number
  assignments: Assignment[]
  blocked: boolean
  dueState: DueState
  /** On GET /tasks/:id only. */
  waitsFor?: TaskLink[]
  neededBy?: TaskLink[]
  checklist?: ChecklistItem[]
}

export interface TaskInput {
  matterId?: number
  title?: string
  description?: string
  priority?: Priority
  dueOn?: string
  remindOn?: string
  escalateOn?: string
  needsApproval?: boolean
  assigneeStaffId?: number
  version?: number
}

export interface TaskFilters {
  matterId?: number
  mine?: boolean
  staffId?: number
  /** active (default), open, awaiting_approval, done, cancelled, all */
  status?: string
  due?: '' | 'overdue' | 'today' | 'week' | 'reminders'
  escalated?: boolean
}

function query(params: Record<string, string | number | boolean | undefined>): string {
  const parts = Object.entries(params)
    .filter(([, value]) => value !== undefined && value !== '' && value !== false)
    .map(([key, value]) => `${key}=${encodeURIComponent(String(value))}`)
  return parts.length ? `?${parts.join('&')}` : ''
}

export async function listTasks(
  filters: TaskFilters,
  page = 1,
  perPage = 25,
): Promise<{ items: Task[]; meta: PageMeta }> {
  const res = await api.get<Task[]>(`/tasks${query({ ...filters, page, perPage })}`)
  return { items: res.data, meta: res.meta as unknown as PageMeta }
}
export const getTask = async (id: number) => (await api.get<Task>(`/tasks/${id}`)).data
export const createTask = async (input: TaskInput) => (await api.post<Task>('/tasks', input)).data
export const updateTask = async (id: number, input: TaskInput) =>
  (await api.patch<Task>(`/tasks/${id}`, input)).data
export const actOnTask = async (id: number, action: TaskAction, version: number, note = '') =>
  (await api.post<Task>(`/tasks/${id}/${action}`, { version, note })).data

export const assignTask = async (taskId: number, staffId: number, role: 'assignee' | 'approver') =>
  (await api.post<Task>('/task-assignments', { taskId, staffId, role })).data
export const unassign = async (id: number) => {
  await api.delete<null>(`/task-assignments/${id}`)
}

export const addTaskDependency = async (taskId: number, dependsOnTaskId: number) =>
  (await api.post<Task>('/task-dependencies', { taskId, dependsOnTaskId })).data
export const removeTaskDependency = async (id: number) => {
  await api.delete<null>(`/task-dependencies/${id}`)
}

export const addChecklistItem = async (taskId: number, label: string) =>
  (await api.post<ChecklistItem>('/task-checklists', { taskId, label })).data
export const tickChecklistItem = async (id: number, isDone: boolean, version: number) =>
  (await api.patch<ChecklistItem>(`/task-checklists/${id}`, { isDone, version })).data
export const removeChecklistItem = async (id: number) => {
  await api.delete<null>(`/task-checklists/${id}`)
}

// ---- helpers --------------------------------------------------------------------------

const LABELS: Record<string, string> = {
  awaiting_approval: 'Awaiting approval',
  due_today: 'Due today',
}

export const labelOf = (value: string) =>
  LABELS[value] ?? (value ? value.charAt(0).toUpperCase() + value.slice(1).replace(/_/g, ' ') : '')

export const severityOfStatus: Record<TaskStatus, string> = {
  open: 'info',
  awaiting_approval: 'warn',
  done: 'success',
  cancelled: 'secondary',
}

/** What to show beside a task's due date. Empty for nothing. */
export function dueBadge(task: Pick<Task, 'dueState'>): { label: string; severity: string } | null {
  switch (task.dueState) {
    case 'overdue':
      return { label: 'Overdue', severity: 'danger' }
    case 'today':
      return { label: 'Due today', severity: 'warn' }
    case 'reminder':
      return { label: 'Coming up', severity: 'info' }
    default:
      return null
  }
}

/** The actions open to a user on this task, in the order to show them. */
export function actionsFor(
  task: Pick<Task, 'status' | 'blocked'>,
  can: (permission: string) => boolean,
): TaskAction[] {
  const actions: TaskAction[] = []
  if (can('tasks.manage')) {
    if (task.status === 'open' && !task.blocked) actions.push('complete')
    if (task.status === 'done' || task.status === 'cancelled') actions.push('reopen')
  }
  if (task.status === 'awaiting_approval' && can('tasks.approve')) actions.push('approve', 'reject')
  if (can('tasks.manage') && (task.status === 'open' || task.status === 'awaiting_approval'))
    actions.push('cancel')
  return actions
}

/** "Avery Assigned, Bailey Boss" for the people doing a task. */
export const assigneeNames = (task: Pick<Task, 'assignments'>) =>
  task.assignments
    .filter((a) => a.role === 'assignee')
    .map((a) => a.name)
    .join(', ')

/** Steps grouped by stage, in stage order; steps with no stage come last. */
export function stepsByStage(
  version: Pick<WorkflowVersion, 'stages' | 'steps'>,
): { stage: WorkflowStage | null; steps: WorkflowStep[] }[] {
  const stages = [...version.stages].sort((a, b) => a.sortOrder - b.sortOrder || a.id - b.id)
  const groups: { stage: WorkflowStage | null; steps: WorkflowStep[] }[] = stages.map((stage) => ({
    stage,
    steps: version.steps.filter((s) => s.stageId === stage.id),
  }))
  const loose = version.steps.filter(
    (s) => s.stageId === '' || !stages.some((st) => st.id === s.stageId),
  )
  if (loose.length) groups.push({ stage: null, steps: loose })
  return groups
}

/** "Due 7 days after start, remind 2 days before, escalate 3 days after". */
export function describeTiming(
  step: Pick<WorkflowStep, 'dueOffsetDays' | 'remindBeforeDays' | 'escalateAfterDays'>,
): string {
  if (step.dueOffsetDays === '') return 'No due date'
  const days = (n: number) => `${n} day${n === 1 ? '' : 's'}`
  const parts = [
    step.dueOffsetDays === 0
      ? 'Due on the start day'
      : `Due ${days(step.dueOffsetDays)} after start`,
  ]
  if (step.remindBeforeDays !== '') parts.push(`remind ${days(step.remindBeforeDays)} before`)
  if (step.escalateAfterDays !== '') parts.push(`escalate ${days(step.escalateAfterDays)} after`)
  return parts.join(', ')
}
