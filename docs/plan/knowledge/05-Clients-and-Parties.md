# Step 5 — Clients and Parties

## Concepts and business rules

Every client is a contact but not every contact is a client. Individuals and organisations have distinct details; estates and trusts may require separate master records. Authority, identity, billing recipient and correspondence recipient differ.

## Practical example and follow-up

ABC Pty Ltd is the client; director John may instruct only if authorised. Sarah may be a beneficiary on one matter and purchaser/client on another.

## Software design and implementation

contacts, contact_individuals, contact_organisations, contact_names, contact_relationships, contact_verifications, contact_authorities, clients, matter_clients, matter_participants, matter_participant_roles. Controlled merge, historical names and snapshots.

## Related module specification: A04

# A04 — Contact Management

## Responsibility and business rules
Separate individual and organisation; deduplicate with reviewed merge and historical aliases.

## Candidate owned tables
`contacts`, `contact_individuals`, `contact_organisations`, `contact_addresses`, `contact_emails`, `contact_phones`, `contact_relationships`, `contact_verifications`, `contact_authorities`

## Minimum acceptance test
Joint spouses remain distinct contacts.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: A05

# A05 — Client Management

## Responsibility and business rules
Client profile links contact; preserve former clients for conflicts.

## Candidate owned tables
`clients`

## Minimum acceptance test
Unique firm/contact and client number.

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

