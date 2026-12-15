# Step 12 — Legal Correspondence

## Concepts and business rules

Communication includes email, letters, calls, meetings, SMS and portal. Thread and individual messages distinct; actual sender/recipient snapshots, BCC restricted. Provider acceptance is not delivery or legal service.

## Practical example and follow-up

Email includes signed agreement, revised instruction and meeting request: create linked document, instruction and task separately. Ambiguous matter association goes to review.

## Software design and implementation

communications, participants, attachments, threads, file notes, instructions; Graph/Gmail adapters, deduplication, retries, restricted portal publication. Recording consent, payment fraud verification and AI prompt injection controls.

## Related module specification: B10

# B10 — Communication Management

## Responsibility and business rules
Email/calls/notes; ambiguous matter filing reviewed; preserve original.

## Candidate owned tables
`communications`, `communication_participants`, `communication_threads`, `communication_documents`, `file_notes`

## Minimum acceptance test
Duplicate provider message not imported twice.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: B03

# B03 — Engagement Management

## Responsibility and business rules
Scope, authority, acceptance evidence and superseding instructions.

## Candidate owned tables
`engagements`, `engagement_matters`, `instructions`, `engagement_acceptances`

## Minimum acceptance test
Preserve previous instructions.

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


## Related module specification: G06

# G06 — AI Communication

## Responsibility and business rules
Consent, intake, transfer and verified notes.

## Candidate owned tables
`voice_sessions`, `transcription_reviews`

## Minimum acceptance test
Caller identity alone cannot authorize disclosure.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.

