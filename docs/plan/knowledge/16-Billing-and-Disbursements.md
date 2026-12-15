# Step 16 — Billing and Disbursements

## Concepts and business rules

One invoice engine for hourly, fixed, milestone, split and consolidated charges. Supplier liability/payment and client recovery differ. Draft reserves do not post; posted records corrected through controlled adjustments.

## Practical example and follow-up

Office-paid recoverable disbursement may be billed; authorised trust-paid item must not be recovered twice. Partial payment allocates to invoices; credit note differs from refund or bad debt.

## Software design and implementation

invoices, lines, allocations, payments, credit_notes, disbursements. Atomic posting, locks, idempotency, tax snapshots, AR ageing. External sync after commit; trust transfer separately authorised.

## Related module specification: C03

# C03 — Disbursement Management

## Responsibility and business rules
Distinguish firm-paid, trust-paid and client-paid costs; tax review.

## Candidate owned tables
`disbursements`, `disbursement_documents`

## Minimum acceptance test
No double recovery of trust-paid expense.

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

