# Step 19 — Legal Compliance

## Concepts and business rules

Cross-module obligations, controls, evidence and risks. Applicability depends on jurisdiction and actual service. AML/CTF designated services, identity/authority/beneficial ownership, sanctions screening, CPD, practising certificates, privacy, undertakings and incidents require review.

## Practical example and follow-up

Matter activation checks conflict, engagement, applicable costs and AML controls. Screening match is not guilt; no override of statutory prohibition. Undertaking records exact commitment and release evidence.

## Software design and implementation

Versioned requirements, risk register, compliance checks, evidence, incident and complaint registers. Synchronous gates, async monitoring, restricted reporting, retention and legal holds. Verify current 2026 AML reforms and NSW rules with qualified advisers.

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


## Related module specification: D03

# D03 — Audit Management

## Responsibility and business rules
Append-only actor, action, entity, correlation and redacted changes.

## Candidate owned tables
`audit_logs`

## Minimum acceptance test
Ordinary users cannot alter audit events.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: D04

# D04 — Records Governance

## Responsibility and business rules
Category-specific retention, holds and approved disposal.

## Candidate owned tables
`retention_policies`, `legal_holds`, `legal_hold_records`, `disposal_reviews`

## Minimum acceptance test
Active hold blocks destruction.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.

