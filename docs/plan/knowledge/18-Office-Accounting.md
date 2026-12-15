# Step 18 — Office Accounting

## Concepts and business rules

Firm money differs from trust money and estate money. One authoritative general ledger per legal entity, double entry, AR/AP, bank reconciliation, GST and reporting. Cash/noncash BAS basis differs from revenue recognition.

## Practical example and follow-up

Trust-to-office transfer creates separately authorised linked entries; GST generally 10% where applicable. Office financial year July–June differs from NSW trust reporting year.

## Software design and implementation

Initially integrate Xero/MYOB as authoritative office GL, internal legal billing authoritative for invoices; external IDs and sync reconciliation, no dual editing. Explicit accounting treatment for recoverable disbursements.

## Related module specification: C06

# C06 — Office Accounting

## Responsibility and business rules
External GL initially; one authoritative GL; AR/AP and tax integration.

## Candidate owned tables
`office_accounts`, `office_journals`, `office_journal_lines`, `accounting_sync_records`

## Minimum acceptance test
Retry does not duplicate external invoice.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: C04

# C04 — Billing and Receivables

## Responsibility and business rules
Draft reserves; atomic issue; immutable posting; partial payment and credit.

## Candidate owned tables
`invoices`, `invoice_lines`, `invoice_time_allocations`, `invoice_disbursement_allocations`, `payments`, `payment_allocations`, `credit_notes`

## Minimum acceptance test
Concurrent invoices cannot allocate same charge.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: A08

# A08 — Integration Management

## Responsibility and business rules
Encrypted credentials, adapters, webhook verification and reconciliation.

## Candidate owned tables
`integration_connections`, `integration_jobs`, `external_references`

## Minimum acceptance test
Duplicate webhook safe.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.

