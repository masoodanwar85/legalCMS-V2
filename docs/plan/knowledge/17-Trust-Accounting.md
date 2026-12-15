# Step 17 — Trust Accounting

## Concepts and business rules

NSW-focused regulated track: pooled general trust bank versus individual ledgers; controlled money, transit, written directions, powers and statutory deposits differ. Dedicated balanced posting, authority, reconciliation and permanent records.

## Practical example and follow-up

$400k bank plus $100k statutory deposit can correspond to $500k client liabilities in illustrative reconciliation. Two concurrent withdrawals of $7k and $6k against $10k must not both succeed.

## Software design and implementation

Separate trust accounts/ledgers/journals/lines/receipts/payments/reconciliation/registers. Lock funds, preserve corrections, record actual irregularities, report as required. Rule 42 withdrawal procedures vary; Rule 48 monthly reconciliation timing and annual reporting need current verification. Formal assessment before production; no AI posting.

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

