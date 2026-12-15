# Step 1 — Australian Legal System

## Concepts and business rules

Federal and state jurisdictions coexist; legislation, delegated legislation and case law are distinct sources. Courts and tribunals have different jurisdiction; solicitors manage instructions and barristers may provide specialist advocacy. A matter is not necessarily a proceeding.

## Practical example and follow-up

A NSW probate matter may have one court application; a will preparation matter may have none. Husband and wife remain separate contacts even when jointly retained: identity, signatures, authority, conflicts and ownership can differ.

## Software design and implementation

jurisdictions, courts, court_locations, matter_types, matter_proceedings; many-to-many matter_clients. Display joint names without merging identities.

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

