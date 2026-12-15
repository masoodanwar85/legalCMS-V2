# Step 20 — Matter Closure

## Concepts and business rules

Legal conclusion, formal closure, archive and disposal are distinct. Closure checklist combines legal, financial, custody and records requirements; unpaid AR may remain. Trust zero is a firm standard subject to legitimate exceptions.

## Practical example and follow-up

Additional estate asset may reopen same engagement; collecting an old invoice need not reopen. Open child matters trigger review, not automatic closure.

## Software design and implementation

closure_requests, checks, approvals, reopening history, retention policies, legal holds. Logical archive initially; revalidate before closure, preserve financial/custody operations; disposal covers derived indexes and backup expiry.

## Related module specification: B12

# B12 — Matter Closure and Archiving

## Responsibility and business rules
Review legal work, trust, deadlines, records and finance; reopen with history.

## Candidate owned tables
`closure_requests`, `closure_checks`, `matter_closure_cycles`

## Minimum acceptance test
Payment on closed invoice need not reopen matter.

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

