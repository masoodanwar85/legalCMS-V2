# Step 21 — Practice-Specific Workflows

## Concepts and business rules

Common matter engine plus configurable workflows plus specialised modules. Wills capture appointments/gifts/residue; probate obtains grant; estate administration realises assets and distributes. Estate accounting is not trust accounting.

## Practical example and follow-up

Estate master shared across probate, administration and property sale subject to permissions. External will/grant supported. Conveyancing, family, litigation and commercial use common foundation plus dedicated data.

## Software design and implementation

estates, estate_matters, assets, valuations, liabilities, entitlements, distribution plans, estate journals; practice module contracts and enablement. Deterministic approved clauses and verified entitlements.

## Related module specification: E01

# E01 — Wills and Estate Planning

## Responsibility and business rules
Testator, executors, guardians, trustees, contingent gifts, residue, approved execution.

## Candidate owned tables
`will_details`, `will_appointments`, `will_gifts`, `will_residue_shares`, `custody_records`

## Minimum acceptance test
Residue and conditional gifts validated by approved rules.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: E02

# E02 — Probate

## Responsibility and business rules
External will supported; grant type, notices, lodgement and requisitions.

## Candidate owned tables
`estates`, `estate_matters`, `probate_applications`, `probate_grants`, `probate_requisitions`

## Minimum acceptance test
No dependency on prior wills matter.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: E03

# E03 — Estate Administration

## Responsibility and business rules
Estate accounting separate from trust; reserves and approved distributions.

## Candidate owned tables
`estate_assets`, `estate_valuations`, `estate_liabilities`, `estate_realisations`, `estate_income`, `estate_expenses`, `estate_entitlements`, `estate_distribution_plans`, `estate_distributions`, `estate_journals`, `estate_journal_lines`

## Minimum acceptance test
Distribution cannot exceed approved available amount.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: E04

# E04 — Conveyancing and Property

## Responsibility and business rules
Purchase/sale, conditions, searches and settlement; external integration later.

## Candidate owned tables
`properties`, `conveyancing_details`, `settlement_adjustments`

## Minimum acceptance test
Preserve verified settlement figures.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: E05

# E05 — Family Law

## Responsibility and business rules
Restricted family records, property and parenting workflows.

## Candidate owned tables
`family_matter_details`, `family_relationships`, `parenting_arrangements`

## Minimum acceptance test
No automatic access across related matters.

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


## Related module specification: E07

# E07 — Commercial and Corporate Law

## Responsibility and business rules
Corporate transactions, due diligence and completion.

## Candidate owned tables
`corporate_matter_details`, `due_diligence_items`, `completion_conditions`

## Minimum acceptance test
Outstanding conditions visible before completion.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: E08

# E08 — Employment Law

## Responsibility and business rules
Employment agreements and disputes; jurisdiction-specific requirements pending.

## Candidate owned tables
`employment_matter_details`, `employment_claims`

## Minimum acceptance test
Verified deadlines and source recorded.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: E09

# E09 — Immigration Law

## Responsibility and business rules
Application evidence and status; specialist legal validation pending.

## Candidate owned tables
`immigration_matter_details`, `immigration_applications`

## Minimum acceptance test
No autonomous submission.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.

