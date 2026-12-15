# Step 8 — Matters and Cases

## Concepts and business rules

Matter is central operational workspace, not owner of every record. Multiple clients, participants, team members and proceedings. Separate status from workflow stage, stable matter number from court reference.

## Practical example and follow-up

Estate administration parent with probate and property sale children where each is genuine legal work. Use matter groups for reporting-only grouping; unrelated matters merely share a client. Trust funds do not automatically transfer between matters.

## Software design and implementation

matters, matter_clients, matter_team_members, matter_relationships, matter_groups; prevent circular hierarchy. Independent billing/access/closure. Workspace reads authoritative module summaries, no editable balances.

## Related module specification: B04

# B04 — Matter Management

## Responsibility and business rules
Multiple clients and roles; status separate from stage; parent own work; group for aggregation.

## Candidate owned tables
`matters`, `matter_clients`, `matter_participants`, `matter_participant_roles`, `matter_team_members`, `matter_relationships`, `matter_groups`

## Minimum acceptance test
Reject circular parent links and cross-firm clients.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: B11

# B11 — Court Proceedings

## Responsibility and business rules
Court case separate from matter; filing and service distinct; evidence and orders.

## Candidate owned tables
`proceedings`, `matter_proceedings`, `proceeding_participants`, `hearings`, `court_orders`, `court_order_obligations`, `document_filings`, `document_services`

## Minimum acceptance test
Adjournment preserves listing history.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: B12

# B12 — Matter Closure and Archiving

## Responsibility and business rules
Review legal work, trust, deadlines, records and finance; reopen with history.

## Candidate owned tables
`closure_requests`, `closure_checks`, `matter_closure_cycles`

## Minimum acceptance test
Payment on closed invoice need not reopen matter.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.

