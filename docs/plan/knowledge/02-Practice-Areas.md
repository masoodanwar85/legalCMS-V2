# Step 2 — Practice Areas

## Concepts and business rules

Practice area is broad, matter type is a specific service, subtype is optional. Workflow is separate from classification. Configure jurisdiction-specific roles, fields, templates, tasks and deadlines.

## Practical example and follow-up

Property law → conveyancing → purchase or sale. Probate and wills share the matter engine but have specialised records.

## Software design and implementation

practice_areas, matter_types, matter_subtypes, matter_type_jurisdictions, workflow_templates, matter_type_roles; use dedicated relational tables for complex estate and property data, not one matter table per practice.

## Related module specification: A06

# A06 — System Configuration

## Responsibility and business rules
Version jurisdiction settings; atomic business numbers.

## Candidate owned tables
`jurisdictions`, `practice_areas`, `matter_types`, `matter_subtypes`, `number_sequences`

## Minimum acceptance test
Concurrent numbering unique.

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


## Related module specification: B05

# B05 — Workflow Management

## Responsibility and business rules
Versioned templates, parallel stages, conditional tasks, gates.

## Candidate owned tables
`workflow_templates`, `workflow_versions`, `workflow_instances`, `workflow_stages`, `workflow_dependencies`

## Minimum acceptance test
Existing instance unaffected by new template.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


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

