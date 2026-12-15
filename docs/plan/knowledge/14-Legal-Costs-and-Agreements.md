# Step 14 — Legal Costs and Agreements

## Concepts and business rules

Estimate, disclosure, agreement and invoice are separate. Professional fees and disbursements have line-level tax treatment. Version agreements and applied rates; estimate is not necessarily cap.

## Practical example and follow-up

Agreement-specific rate overrides defaults; monitor incurred and forecast costs, review significant changes. Third-party payer is not necessarily client.

## Software design and implementation

costs_agreements, versions, charging_rules, rate schedules, disclosures, acceptance evidence. Fixed precision decimal; preserve historical applied rates. Advance may be trust.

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

