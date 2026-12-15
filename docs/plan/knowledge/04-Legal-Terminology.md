# Step 4 — Legal Terminology

## Concepts and business rules

Enquiry, instructions, retainer, scope, costs disclosure and engagement are distinct. Matter, case, proceeding, hearing and appeal are not interchangeable. Filing differs from service; judgment differs from operative orders. Confidentiality differs from privilege.

## Practical example and follow-up

John may be executor, applicant and beneficiary in probate; Sarah may be beneficiary but not client. A $3,000 trust receipt is not earned revenue.

## Software design and implementation

Use role junctions, separate filing/service events and evidence, separate trust, WIP and receivable records. Document states include draft, approved, executed and filed as applicable.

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


## Related module specification: B08

# B08 — Document Management

## Responsibility and business rules
Private storage, immutable versions, malware scan, exact version approval.

## Candidate owned tables
`documents`, `document_versions`, `document_version_files`, `stored_files`

## Minimum acceptance test
Unauthorised download denied.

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


## Related module specification: C05

# C05 — Trust Accounting

## Responsibility and business rules
Independent regulated engine; receipts, payments, journals, controlled money and statutory deposits.

## Candidate owned tables
`trust_accounts`, `trust_ledgers`, `trust_transactions`, `trust_entries`, `trust_reconciliations`, `trust_authorities`, `trust_statements`

## Minimum acceptance test
Concurrent withdrawals cannot overspend; three-way reconciliation.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.

