# Step 15 — Time Recording

## Concepts and business rules

Actual duration differs from chargeable duration; billable, fixed-fee included, matter nonbillable and general nonbillable. Approval, billing and adjustment states independent.

## Practical example and follow-up

A 42-minute activity may be charged according to agreed increments; fixed-fee time tracks internal cost without duplicate hourly billing.

## Software design and implementation

time_entries, timer_sessions, rate snapshots, invoice_time_allocations. Server-side timer, overlap detection, partial billing, immutable history; utilisation uses actual time. AI suggestions are not proof of duration.

## Related module specification: C02

# C02 — Time Recording

## Responsibility and business rules
Actual seconds vs chargeable duration; WIP; partial allocations.

## Candidate owned tables
`time_entries`, `timer_sessions`, `time_adjustments`

## Minimum acceptance test
No duplicate billing; fixed fee time not charged twice.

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

