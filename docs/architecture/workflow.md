# Workflow and tasks (plan modules B05 and B06)

Group 9. The `workflow` module, which depends on `core`, `setup`, `clients`
and `matters`.

A **workflow template** is a firm's standard list of steps for a kind of
matter (for example "Probate application"). Its steps are grouped into
stages, carry working dates counted from the day the workflow starts, and
can wait for each other. **Starting** a template on a matter copies its
published steps into **tasks** on that matter, dated and assigned. Tasks can
also be added by hand.

    template ─has─> versions: draft ─publish─> published ─(next publish)─> retired
                                                   │
                                        start on a matter
                                                   ▼
                       workflow instance (pinned to that version) ─> tasks

    task: open ─complete─> done
            │       └─(needs approval)─> awaiting approval ─approve─> done
            │                                     └─reject (note)─> open
            └─cancel─> cancelled          done / cancelled ─reopen─> open

**Task dates are internal working dates, not legal deadlines.** Court and
statutory deadlines, with their revision history, belong to the calendar and
court module (B07, group 10). Changing a task's date never changes a court
deadline, as the plan requires.

## Tables

Migration `2026_12_18_100000_create_workflow_tables`. Every table has
`firm_id`. Links between the firm's own rows use composite `(x_id, firm_id)`
keys with `ON DELETE CASCADE`. Optional links (a template's matter type, a
step's stage) are single-column `SET NULL` keys checked by the service.

| Table | What it holds |
| --- | --- |
| `workflow_templates` | Name (unique per firm), description, matter type (none: any type), whether it can be started. Versioned. |
| `workflow_versions` | Version number (unique per template), status (draft, published, retired), when and by whom it was published, notes. |
| `workflow_stages` | A version's stages, in order. |
| `workflow_steps` | Title, description, stage, due offset in days from the start, reminder days before due, escalation days after due, the matter team role to assign, whether it needs approval, an optional condition (a matter custom field key and value), checklist items (JSON), order. Not in the plan's list; the plan names stages but not the steps in them. |
| `workflow_dependencies` | Step waits for step, within a version. Unique pair. |
| `workflow_instances` | A template version started on a matter: status (active, completed, cancelled), start date, who started it, when it finished. |
| `tasks` | Matter, workflow instance and step (if any), stage name, title, description, status (open, awaiting approval, done, cancelled), priority, due, remind and escalate dates, when it was escalated, whether it needs approval, who submitted, completed and approved it, the approval note, order. Versioned. |
| `task_assignments` | Staff member and role on a task: assignee, approver, or escalation. Unique per task, staff member and role. |
| `task_dependencies` | Task waits for task, on the same matter. Unique pair. |
| `task_checklists` | A task's checklist items: label, done, when and by whom. |

Permissions migration `2026_12_18_100100_seed_workflow_permissions`.

## Decisions

- **A running workflow is pinned to its version** (the plan's acceptance test).
  Tasks are copied when a workflow starts, so publishing a new version, or
  editing a draft, never changes work already under way.
- **Only a draft can be edited.** Publishing needs at least one step and
  retires the previously published version. "Change steps" starts a new draft
  copied from the published version; there is at most one draft at a time
  (a second is a 409).
- **A template that has been used cannot be deleted** (409); switch it off
  instead. A template tied to a matter type can only start on matters of that
  type. A closed matter cannot start a workflow.
- **Conditional steps** are included only when the matter's custom field has
  the given value (for example `property_included` = `Yes`). When a step is
  skipped, the steps after it wait for whatever it was waiting for, so the
  order still holds.
- **Assignment by team role:** a step for "the matter's paralegal" is assigned
  to the matter's team members in that role when it starts. A step with no
  role, or a matter with nobody in that role, is left for someone to assign.
- **Dependencies refuse loops** (422), for steps and for tasks, and a task
  can only wait for another task on the same matter.
- **Completing a task** is refused while it waits for an unfinished task or
  has an unticked checklist item. A task that needs approval goes to
  "awaiting approval"; **the person who submitted it cannot approve it**
  (four eyes). Sending it back needs a note. Any user with `tasks.approve`
  other than the submitter can approve; naming an approver on a task shows
  who is expected to, but does not yet limit approval to them.
- **Only approvers can switch approval on or off** for a task (403 for
  others), so staff cannot drop the approval a workflow step requires.
- **A task changes only while it is open.** Its details, checklist and
  dependencies are frozen while it waits for approval (send it back first)
  and once it is done or cancelled (reopen it first). A task whose workflow
  was cancelled cannot be reopened. No task is added or
  reopened on a closed matter.
- **Only active staff who can see the matter** are put on a task: by hand
  (422 otherwise), from a step's team role, or by escalation (skipped).
- **Reminders** are a computed state, not a message: each task shows
  overdue, due today, or "coming up" once its remind date has come, and the
  task list filters on each. There is no email or SMS yet (no notifications
  module).
- **Escalation** runs from the module's scheduler every day at 06:00 server
  time (`workflow-escalate-tasks`). An open or awaiting-approval task whose
  escalate date has come is escalated once: the matter's supervisors (or, if
  none, its responsible person) are added as escalation assignees and the
  matter timeline records it. Each task is claimed under a row lock, so two
  runs cannot escalate it twice; under that lock the task's status and date
  are checked again. Moving the escalate date clears the flag.
- **A workflow completes when its last task does,** even when two people
  finish the last two tasks at the same moment: the instance row is locked
  and the unfinished tasks are counted with a locking read.
- **"My tasks"** means tasks assigned to a staff record linked to the
  signed-in user.
- **Walls apply:** a task on a matter the user is walled out of is a 404 and
  absent from every list.
- Starting a workflow, cancelling it and escalating a task are written to the
  matter timeline. Cancelling a workflow cancels its unfinished tasks.

## Endpoints

| Method and path | Permission | Notes |
| --- | --- | --- |
| `GET /api/v1/workflow-templates`, `GET .../:id` | `tasks.view` | One template includes its versions |
| `POST /api/v1/workflow-templates`, `PATCH .../:id`, `DELETE .../:id` | `workflow.manage` | `{ name, description?, matterTypeId?, isActive?, version? }`; creating one makes an empty draft |
| `GET /api/v1/workflow-versions/:id` | `tasks.view` | Stages, steps (with checklist and `dependsOn`) and dependencies |
| `POST /api/v1/workflow-versions`, `DELETE .../:id` | `workflow.manage` | `{ templateId }`: a new draft copied from the published version; delete discards a draft |
| `POST /api/v1/workflow-versions/:id/publish` | `workflow.manage` | `{ version }` |
| `POST/PATCH/DELETE /api/v1/workflow-stages` | `workflow.manage` | `{ workflowVersionId, name, sortOrder? }`; drafts only |
| `POST/PATCH/DELETE /api/v1/workflow-steps` | `workflow.manage` | `{ workflowVersionId, title, stageId?, description?, dueOffsetDays?, remindBeforeDays?, escalateAfterDays?, assignRole?, needsApproval?, conditionFieldKey?, conditionValue?, checklist?, sortOrder? }`; drafts only |
| `POST /api/v1/workflow-dependencies`, `DELETE .../:id` | `workflow.manage` | `{ stepId, dependsOnStepId }`; answers with the version |
| `GET /api/v1/workflow-instances?matterId=`, `GET .../:id` | `tasks.view` | |
| `POST /api/v1/workflow-instances` | `tasks.manage` | `{ matterId, templateId, startOn? }` (today if blank) |
| `POST /api/v1/workflow-instances/:id/cancel` | `tasks.manage` | `{ version }` |
| `GET /api/v1/tasks?matterId=&mine=&staffId=&status=&due=&escalated=&page=` | `tasks.view` | `status`: active (default), open, awaiting_approval, done, cancelled, all. `due`: overdue, today, week, reminders |
| `GET /api/v1/tasks/:id` | `tasks.view` | With assignments, `blocked`, `dueState`, `waitsFor`, `neededBy`, checklist and the matter's number and title |
| `POST /api/v1/tasks`, `PATCH .../:id` | `tasks.manage` | `{ matterId, title, description?, priority?, dueOn?, remindOn?, escalateOn?, needsApproval?, assigneeStaffId? }` |
| `POST /api/v1/tasks/:id/complete`, `.../reopen`, `.../cancel` | `tasks.manage` | `{ version }` |
| `POST /api/v1/tasks/:id/approve`, `.../reject` | `tasks.approve` | `{ version, note }`; a note is required to reject |
| `POST /api/v1/task-assignments`, `DELETE .../:id` | `tasks.manage` | `{ taskId, staffId, role: assignee or approver }` |
| `POST /api/v1/task-dependencies`, `DELETE .../:id` | `tasks.manage` | `{ taskId, dependsOnTaskId }` |
| `POST/PATCH/DELETE /api/v1/task-checklists` | `tasks.manage` | `{ taskId, label }` / `{ isDone, label?, version }` |

## Permissions

| Slug | Owner | Staff |
| --- | :---: | :---: |
| `tasks.view`, `tasks.manage` | yes | yes |
| `tasks.approve` | yes | no |
| `workflow.manage` | yes | no |

The owner can grant `tasks.approve` and `workflow.manage` to other roles.

## Screens

- **Tasks** (menu: Matters → Tasks): my tasks or everyone's, filtered by due
  date (overdue, today, this week, reminders) and status. Shows the matter,
  the assignees, due badges, escalation and a lock for a task that is waiting.
- **Task**: details and dates, the checklist, the actions open to the user
  (mark done, approve, send back with a note, reopen, cancel), people
  (assignees and approvers), what it waits for and what needs it.
- **Matter workspace → Tasks card**: the matter's workflows with progress,
  starting one of the published templates that fit the matter, cancelling
  one, the matter's tasks, and adding a task.
- **Workflows** (menu: Settings): templates; one template's details, its
  versions, and the step editor (stages, steps with timing, role, approval,
  condition, checklist and "after these steps"), publish, discard draft and
  "Change steps".

## Tests

`tests/specs/integration/workflow/WorkflowApiSpec.cfc` (10 specs): building a
template, refusing a loop, a frozen published version, a new draft copying
it, a second draft refused and a clerk refused; starting a workflow with
dates, team-role assignment, a skipped conditional step with its dependency
passed on, and a running instance untouched by a new version; completing in
order, after the checklist, with approval by someone else (self-approval
refused, a reject needs a note) and the instance completing; task dependency
loops and cross-matter dependencies refused; my tasks and overdue; one
escalation to the supervisor; approval switched only by approvers, no
changes while waiting for approval, no reopening in a cancelled workflow;
no walled-out or other firm's staff assigned and no task on a closed matter;
a walled matter's tasks hidden; and firm isolation across the task,
instance, checklist, assignment, template, version and step endpoints, with
nothing changed afterwards.

Front end: `web/src/modules/workflow/__tests__/api.spec.ts` (actions per
status and permission, due badges, steps by stage, timing text, labels).

## Not built yet

- Court and statutory deadlines with revisions (B07, group 10).
- Email or SMS reminders and escalation notices: there is no notifications
  module yet. Reminders are shown in the app only.
- A per-firm time zone: escalation runs at 06:00 server time and compares
  dates on the server's calendar.
- Parallel "gates" beyond dependencies (the plan mentions gates; today a step
  waits for named steps, which covers sequential and parallel stages).
- Approving a document version (group 11, documents).
- Limiting approval to the approvers named on a task.
- Re-planning running tasks when a template changes: by design they keep the
  version they started with.
