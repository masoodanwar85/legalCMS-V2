import { describe, expect, it } from 'vitest'
import {
  actionsFor,
  assigneeNames,
  describeTiming,
  dueBadge,
  labelOf,
  stepsByStage,
  type WorkflowStage,
  type WorkflowStep,
} from '../api'

const step = (over: Partial<WorkflowStep>): WorkflowStep => ({
  id: 1,
  workflowVersionId: 1,
  stageId: '',
  title: 'Step',
  description: '',
  dueOffsetDays: '',
  remindBeforeDays: '',
  escalateAfterDays: '',
  assignRole: '',
  needsApproval: false,
  conditionFieldKey: '',
  conditionValue: '',
  checklist: [],
  sortOrder: 0,
  dependsOn: [],
  version: 1,
  ...over,
})

const stage = (id: number, sortOrder: number): WorkflowStage => ({
  id,
  workflowVersionId: 1,
  name: `Stage ${id}`,
  sortOrder,
  version: 1,
})

describe('actionsFor', () => {
  const all = () => true
  const only =
    (...granted: string[]) =>
    (permission: string) =>
      granted.includes(permission)

  it('offers completing an open task that waits for nothing', () => {
    expect(actionsFor({ status: 'open', blocked: false }, all)).toEqual(['complete', 'cancel'])
  })

  it('does not offer completing a blocked task', () => {
    expect(actionsFor({ status: 'open', blocked: true }, all)).toEqual(['cancel'])
  })

  it('offers approval only to approvers', () => {
    const task = { status: 'awaiting_approval' as const, blocked: false }
    expect(actionsFor(task, all)).toEqual(['approve', 'reject', 'cancel'])
    expect(actionsFor(task, only('tasks.manage'))).toEqual(['cancel'])
    expect(actionsFor(task, only('tasks.approve'))).toEqual(['approve', 'reject'])
  })

  it('offers reopening finished tasks, and nothing to viewers', () => {
    expect(actionsFor({ status: 'done', blocked: false }, all)).toEqual(['reopen'])
    expect(actionsFor({ status: 'cancelled', blocked: false }, all)).toEqual(['reopen'])
    expect(actionsFor({ status: 'open', blocked: false }, only('tasks.view'))).toEqual([])
  })
})

describe('dueBadge', () => {
  it('flags overdue, today and reminders only', () => {
    expect(dueBadge({ dueState: 'overdue' })?.severity).toBe('danger')
    expect(dueBadge({ dueState: 'today' })?.label).toBe('Due today')
    expect(dueBadge({ dueState: 'reminder' })?.label).toBe('Coming up')
    expect(dueBadge({ dueState: 'upcoming' })).toBeNull()
    expect(dueBadge({ dueState: 'finished' })).toBeNull()
  })
})

describe('stepsByStage', () => {
  it('groups steps in stage order, with loose steps last', () => {
    const groups = stepsByStage({
      stages: [stage(2, 2), stage(1, 1)],
      steps: [step({ id: 10, stageId: 2 }), step({ id: 11 }), step({ id: 12, stageId: 1 })],
    })
    expect(groups.map((g) => g.stage?.id ?? null)).toEqual([1, 2, null])
    expect(groups.map((g) => g.steps.map((s) => s.id))).toEqual([[12], [10], [11]])
  })

  it('leaves out the loose group when every step has a stage', () => {
    const groups = stepsByStage({ stages: [stage(1, 1)], steps: [step({ stageId: 1 })] })
    expect(groups).toHaveLength(1)
  })
})

describe('describeTiming', () => {
  it('describes each part that is set', () => {
    expect(describeTiming(step({}))).toBe('No due date')
    expect(describeTiming(step({ dueOffsetDays: 0 }))).toBe('Due on the start day')
    expect(
      describeTiming(step({ dueOffsetDays: 7, remindBeforeDays: 1, escalateAfterDays: 3 })),
    ).toBe('Due 7 days after start, remind 1 day before, escalate 3 days after')
  })
})

describe('labels', () => {
  it('reads statuses and roles as words', () => {
    expect(labelOf('awaiting_approval')).toBe('Awaiting approval')
    expect(labelOf('escalation')).toBe('Escalation')
    expect(labelOf('')).toBe('')
  })

  it('names only the people doing the task', () => {
    expect(
      assigneeNames({
        assignments: [
          { id: 1, taskId: 1, staffId: 1, role: 'assignee', name: 'Avery', userId: '' },
          { id: 2, taskId: 1, staffId: 2, role: 'approver', name: 'Bailey', userId: '' },
          { id: 3, taskId: 1, staffId: 3, role: 'assignee', name: 'Casey', userId: '' },
        ],
      }),
    ).toBe('Avery, Casey')
  })
})
