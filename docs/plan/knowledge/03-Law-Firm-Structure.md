# Step 3 — Law Firm Structure

## Concepts and business rules

Distinguish firm, office, department, staff, user, job title, permission role and matter team role. Staff can work across offices and departments. Branches are not necessarily separate accounting entities.

## Practical example and follow-up

A principal supervises a solicitor and paralegal on a matter; an external barrister is not automatically staff. Billing rates may vary by agreement and date.

## Software design and implementation

firms, firm_offices, departments, staff_offices, staff_departments, matter_team_members, practising_certificates, staff_billing_rates; preserve assignments and historical rates.

## Related module specification: A01

# A01 — Firm Management

## Responsibility and business rules
Provision firm and offices; separate legal entity from subscription tenant.

## Candidate owned tables
`firms`, `firm_offices`, `departments`, `firm_settings`

## Minimum acceptance test
Reject cross-firm references.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: A02

# A02 — Staff Management

## Responsibility and business rules
Staff may exist without login; preserve assignment and certificate history.

## Candidate owned tables
`staff`, `job_titles`, `staff_offices`, `staff_departments`, `practising_certificates`

## Minimum acceptance test
Inactive staff cannot receive new assignments.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: A03

# A03 — User and Access Management

## Responsibility and business rules
MFA, membership, role and matter policies; legal authority separate.

## Candidate owned tables
`users`, `firm_users`, `roles`, `permissions`, `user_roles`, `role_permissions`

## Minimum acceptance test
Cross-firm and unauthorised requests denied.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.

