# Step 22 — AI in Legal Practice

## Concepts and business rules

Central provider gateway, structured extraction, authorised tools, RAG, agents and evaluation. Single-document extraction does not require RAG; SQL is authoritative for balances. Start with one orchestrator, not multi-agent complexity.

## Practical example and follow-up

Will extraction: Robert Smith, executor John, substitute Sarah, $20k gift to Emily, residue John/Sarah 50% each; source pages and human verification required.

## Software design and implementation

AI jobs, prompt/schema versions, usage, proposed records and review history. Permission-filtered hybrid retrieval, source references, prompt injection defence, provider retention review. No autonomous legal approval, trust posting or disposal.

## Related module specification: G01

# G01 — AI Foundation

## Responsibility and business rules
Provider abstraction, policies, cost, audit and redaction.

## Candidate owned tables
`ai_providers`, `ai_models`, `ai_prompt_versions`, `ai_runs`, `ai_usage`

## Minimum acceptance test
Provider outage does not stop core work.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: G02

# G02 — Document Intelligence

## Responsibility and business rules
Structured JSON, source page, review then authorised import.

## Candidate owned tables
`extraction_schemas`, `extraction_runs`, `extraction_fields`, `extraction_reviews`

## Minimum acceptance test
Unverified extraction cannot update business records.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: G03

# G03 — Legal AI Assistant

## Responsibility and business rules
Read-only authorised tools initially; context checked server-side.

## Candidate owned tables
`assistant_sessions`, `assistant_messages`, `ai_tool_runs`

## Minimum acceptance test
Cannot retrieve another firm's records.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: G04

# G04 — Knowledge Retrieval

## Responsibility and business rules
Hybrid retrieval, access filtering before model, version and source citations.

## Candidate owned tables
`knowledge_indexes`, `indexed_document_versions`

## Minimum acceptance test
Revoked access removes retrieval eligibility.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: G05

# G05 — AI Agents and Automation

## Responsibility and business rules
Controlled orchestration, approval, retry and limits.

## Candidate owned tables
`agent_definitions`, `agent_runs`, `agent_action_proposals`

## Minimum acceptance test
No autonomous legal or financial posting.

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

