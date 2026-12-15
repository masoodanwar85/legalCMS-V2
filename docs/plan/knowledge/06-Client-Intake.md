# Step 6 — Client Intake

## Concepts and business rules

Enquiry → preliminary assessment → conflict search → consultation/verification → engagement → activation; sequence varies. Capture urgent deadlines early and minimal information before conflict review. Instructions are versioned; one enquiry may produce multiple matters.

## Practical example and follow-up

Estimate $1,500 fees plus $350 disbursements before GST; $1,000 advance may be trust money, not additional revenue. Consultation may itself create obligations.

## Software design and implementation

Separate enquiry, conflict, verification and engagement statuses. Atomic idempotent conversion, reuse contacts, assign team, create tasks and preserve enquiry. AI receptionist proposes records, not clearance.

## Related module specification: B01

# B01 — Client Intake

## Responsibility and business rules
Capture minimal data before conflict; convert once to draft matter.

## Candidate owned tables
`enquiries`, `consultations`, `intake_answers`

## Minimum acceptance test
Repeated conversion cannot duplicate matter.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: B03

# B03 — Engagement Management

## Responsibility and business rules
Scope, authority, acceptance evidence and superseding instructions.

## Candidate owned tables
`engagements`, `engagement_matters`, `instructions`, `engagement_acceptances`

## Minimum acceptance test
Preserve previous instructions.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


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


## Related module specification: C01

# C01 — Legal Costs and Agreements

## Responsibility and business rules
Version estimates and agreements; applied rate snapshot; monitor overruns.

## Candidate owned tables
`cost_estimates`, `cost_disclosures`, `cost_agreements`, `charging_rules`, `staff_billing_rates`

## Minimum acceptance test
New rate does not alter historical charges.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: G06

# G06 — AI Communication

## Responsibility and business rules
Consent, intake, transfer and verified notes.

## Candidate owned tables
`voice_sessions`, `transcription_reviews`

## Minimum acceptance test
Caller identity alone cannot authorize disclosure.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.

