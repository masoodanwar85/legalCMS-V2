# Step 13 — Legal Research

## Concepts and business rules

Overview only; detailed implementation deferred. Distinguish external legal research, internal knowledge and matter DMS. Sources include AustLII, Federal Register, NSW legislation and caselaw, licensed commercial services.

## Practical example and follow-up

Research note cites jurisdiction, version and source; lawyer verifies currency and applicability. Confidential matter documents do not become firm-wide knowledge automatically.

## Software design and implementation

Research notes, references, knowledge permissions; later RAG with citations and authorised licensed access. No claim of complete legal research design.

## Related module specification: F04

# F04 — Legal Research and Knowledge Management

## Responsibility and business rules
Overview only; licensed sources, internal knowledge and citations.

## Candidate owned tables
`knowledge_items`, `research_references`

## Minimum acceptance test
Restricted matter material not firm-wide by default.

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

