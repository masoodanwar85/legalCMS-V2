# Step 7 — Conflict Management

## Concepts and business rules

Search current/former clients, parties, historical names, related entities, enquiries and relevant staff interests. Search matches are evidence, not legal clearance. Practitioner reviews confidentiality, current/former client and own-interest conflicts; consent/barriers only where permitted.

## Practical example and follow-up

Joint executors later disagree: trigger recheck and preserve previous clearance. Exact, fuzzy, alias and relationship searches may find different matches.

## Software design and implementation

Separate search subjects, matches, assessments and decisions; pending/cleared/conditional/declined/recheck statuses. Barriers apply across API, documents, search, exports and AI. NSW conduct rules require current verification.

## Related module specification: B02

# B02 — Conflict Management

## Responsibility and business rules
Search current/former clients, aliases, related parties; lawyer decides; recheck changes.

## Candidate owned tables
`conflict_checks`, `conflict_matches`, `conflict_decisions`, `conflict_consents`

## Minimum acceptance test
No-match result is not automatic clearance.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: D01

# D01 — Legal Compliance

## Responsibility and business rules
Applicable controls and AML designated-service assessment; evidence and approval.

## Candidate owned tables
`compliance_requirements`, `compliance_versions`, `compliance_assessments`, `compliance_evidence`

## Minimum acceptance test
Mandatory failed control blocks action.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: D02

# D02 — Risk Management

## Responsibility and business rules
Risk owner, controls, obligations and escalation.

## Candidate owned tables
`risks`, `risk_assessments`, `incidents`, `undertakings`, `corrective_actions`

## Minimum acceptance test
Undertaking cannot disappear on closure.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.

