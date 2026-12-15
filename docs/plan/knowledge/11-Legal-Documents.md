# Step 11 — Legal Documents

## Concepts and business rules

Logical document, version, file and rendition differ. Private storage, immutable version history, approval of exact version, restore as new version. Approved templates and clauses use controlled merge fields, conditions and repeaters; no arbitrary SQL.

## Practical example and follow-up

A will with two beneficiaries generates repeating clauses from verified instructions. Executed scan is separate from draft; physical original has custody history.

## Software design and implementation

documents, document_versions, stored_files, template_versions, clause_versions, custody records. Preserve generation snapshot; malware checks, encryption, legal holds, permission-filtered search. Signing rules depend on jurisdiction/type.

## Related module specification: B08

# B08 — Document Management

## Responsibility and business rules
Private storage, immutable versions, malware scan, exact version approval.

## Candidate owned tables
`documents`, `document_versions`, `document_version_files`, `stored_files`

## Minimum acceptance test
Unauthorised download denied.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: B09

# B09 — Document Automation

## Responsibility and business rules
Approved merge fields, conditional clauses, repeat sections, snapshot.

## Candidate owned tables
`document_templates`, `template_versions`, `clauses`, `clause_versions`, `generation_runs`

## Minimum acceptance test
Regenerate from same approved inputs reproducibly.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.


## Related module specification: D04

# D04 — Records Governance

## Responsibility and business rules
Category-specific retention, holds and approved disposal.

## Candidate owned tables
`retention_policies`, `legal_holds`, `legal_hold_records`, `disposal_reviews`

## Minimum acceptance test
Active hold blocks destruction.

## Implementation gate
Expand into approved field definitions, API contracts, UI states, authorization matrix and positive/negative tests before coding. This is a logical specification, not a complete physical schema.

