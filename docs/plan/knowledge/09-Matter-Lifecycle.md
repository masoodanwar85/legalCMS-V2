# Step 9 — Matter Lifecycle

## Concepts and business rules

Lifecycle, status, workflow, stage, task, milestone and deadline differ. Version templates from first production use; pin instances. Parallel tasks and controlled revision loops. Legal deadlines require source, calendar, timezone and verification.

## Practical example and follow-up

A grant is verified, triggering next tasks; adding a party triggers conflict recheck. An internal task date change must not alter a court deadline.

## Software design and implementation

workflow_templates, stages, instances, task_dependencies, deadlines, approvals. Prevent cycles, role-based assignment, exact document-version approvals, idempotent event automation. Custom lightweight engine initially.

## Related module specification: B05

# B05 — Workflow Management

## Responsibility and business rules
Versioned templates, parallel stages, conditional tasks, gates.

## Candidate owned tables
`workflow_templates`, `workflow_versions`, `workflow_instances`, `workflow_stages`, `workflow_dependencies`

## Minimum acceptance test
Existing instance unaffected by new template.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: B06

# B06 — Task Management

## Responsibility and business rules
Assignment, dependencies, completion and approval.

## Candidate owned tables
`tasks`, `task_assignments`, `task_dependencies`, `task_checklists`

## Minimum acceptance test
Reject dependency cycles.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: B07

# B07 — Calendar and Deadlines

## Responsibility and business rules
Source, timezone, verified date, reminders; adjournment not automatic extension.

## Candidate owned tables
`calendar_events`, `deadlines`, `deadline_revisions`

## Minimum acceptance test
Preserve original deadline and revision reason.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.

