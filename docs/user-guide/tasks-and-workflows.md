# Tasks and workflows

A **task** is something to do on a matter. A **workflow** is a standard list of
steps for a kind of matter; starting it creates all the tasks at once, with
dates and people filled in.

**Task dates are the firm's own working dates.** Court, limitation and other
legal dates are [deadlines](calendar-and-deadlines.md), kept separately. Moving
a task never moves a deadline.

**Permissions:** View tasks and Manage tasks. Approving needs **Approve tasks**;
building workflows needs **Manage workflow templates**.

## Screens

| Screen | What it shows |
| --- | --- |
| Matters › Tasks | Your tasks or everyone's, filtered by due date and status |
| A task's page | Details, checklist, actions, people, and what it waits for |
| Matter page › Tasks & dates › Tasks card | The matter's workflows with their progress, and its tasks |
| Settings › Workflows | The firm's standard workflows |

## Find your tasks

Open Matters › Tasks. It starts on **My tasks**; choose **Everyone** for the
whole firm. Filter by **Overdue**, **Due today**, **Due this week** or
**Reminders due**.

A task is yours if it is assigned to the staff record linked to your login. If
the list is wrongly empty, ask an administrator to
[link them](firm-staff-and-access.md#add-a-staff-member).

When a task's reminder date comes, the people assigned to it are also sent an
email, once (see [Reminder emails](getting-started.md#reminder-emails)). If
nobody who can work on the matter is assigned, the matter's responsible person
gets it instead. Escalation is shown on the task and the matter, not emailed.

## Add a task

1. On the matter, under **Tasks & dates**, choose **Add task** and type what needs
   doing.
2. Set the due date and who to assign it to, and choose **Add**.
3. Open the task to add a description, priority, reminder date or checklist.

You can only assign people from the matter's team here. On the task's own page
you can add any active staff member who can see the matter.

## Finish a task

1. Open the task and tick every checklist item.
2. Choose **Mark done**.

If **Mark done** is missing, the task is waiting for another one, listed under
**Waits for**. Finish that first. Choose **Reopen** to undo,
unless the matter is closed.

A task marked "Needs approval" goes to Awaiting approval instead of done.

## Approve a task or send it back

1. Open Matters › Tasks, choose **Everyone**, and set the status to **Awaiting
   approval**.
2. Open the task, then choose **Approve**, or type a note and choose **Send
   back**.

You cannot approve a task you marked done yourself. Naming someone as "Approves
it" shows who is expected to, but anyone with the permission can approve.

## Make a task wait for another

On the task, under **Waits for**, choose another task on the same matter and
choose **Add**.

## Escalate late tasks

Set **Escalate on** on a task. If it is still unfinished on that day, the
matter's supervisor is added to it (or the responsible person if there is no
supervisor), it is marked "Escalated", and the timeline records it. This runs
once a day, early in the morning.

## Start a workflow on a matter

1. On the matter, under **Tasks & dates**, choose **Start a workflow** and pick
   one.
2. Set the start date, or leave it blank for today, and choose **Start**.

Only published workflows that fit the matter's type are offered. Steps meant for
a role, such as the matter's paralegal, go to the team members with that role,
so [add the team](matters.md#add-people) first. Steps with nobody in that role
are left for you to assign.

To stop a workflow, choose the cancel button beside it. Its unfinished tasks are
cancelled too and cannot be reopened.

## Build a workflow

1. Open Settings › Workflows. Enter a **Name**, choose a matter type or **Any
   matter type**, and choose **Create**.
2. Add stages with **Add stage** to group the steps. This is optional.
3. Choose **Add step** and fill in:
   - **Title** and **What to do**.
   - **Assign to**: a role on the matter's team.
   - **Due (days after start)**, and when to remind and escalate.
   - **Include**: always, or only when a custom field has a certain value.
   - **After these steps**: which steps must finish first.
   - **Checklist (one item per line)**.
   - Whether someone else must approve it.
4. Choose **Save step**, and repeat.
5. Choose **Publish**. It can now be started on matters.

## Change a workflow

1. Open it and choose **Change steps**. This makes a new draft.
2. Make your changes and choose **Publish**, or **Discard draft** to drop them.

Matters already running the old version keep it. To retire a workflow, untick
**Can be started on matters** and save. One that has been used cannot be
deleted.

## Not available yet

- Escalation notices by email, and any reminders by text.
- Limiting approval to the approvers named on a task.
