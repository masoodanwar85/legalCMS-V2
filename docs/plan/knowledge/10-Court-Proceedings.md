# Step 10 — Court Proceedings

## Concepts and business rules

Matter may have multiple proceedings; parties and representatives may be proceeding-specific. Civil work includes commencement, service, response, case management, resolution, orders and enforcement. Evidence collection, disclosure, admissibility and admission differ.

## Practical example and follow-up

Smith v ABC Pty Ltd, fictional NSW civil claim. Adjournment preserves original listing and does not automatically extend other deadlines. Extract order obligations with source page, verify before creating tasks.

## Software design and implementation

proceedings, proceeding_participants, document_filings, document_services, court_orders, court_order_items, court_order_obligations; evidence chain of custody, legal holds, settlement offers and instructions.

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


## Related module specification: E06

# E06 — Litigation and Dispute Resolution

## Responsibility and business rules
Reuse proceedings; evidence provenance, discovery, privilege and settlement.

## Candidate owned tables
`litigation_details`, `claims`, `issues`, `evidence_items`, `chronology_events`, `settlement_offers`

## Minimum acceptance test
Chronology links to source evidence.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.

