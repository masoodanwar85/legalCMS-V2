# Engagement, closure and keeping files (plan modules B03 and B12, part of D04)

Group 14. Part of the `matters` module ([matters.md](matters.md)); it was held
back from group 8. It records what the firm was engaged to do and who accepted
it, what clients instructed, the checks a matter was closed on, how long its file
is kept, and the legal holds on it.

**It records; it does not judge.** What an engagement must say, when one is
needed, what acceptance is enough, and what must be done before a file is
closed, or how long a file must be kept, have not been verified for this product. Nothing blocks work for want of
an engagement, and no screen says that one is adequate.

## Tables

Migrations `2026_12_24_100000_create_engagement_and_closure_tables`,
`2026_12_24_100200_add_counted_matters_to_closure_checks` and
`2026_12_25_100000_create_retention_and_legal_holds`. Every table
has `firm_id` and composite `(x_id, firm_id)` keys with `ON DELETE CASCADE`.

| Table | What it holds |
| --- | --- |
| `engagements` | Title, scope, exclusions, status (`current`, `superseded`, `ended`), the engagement it replaces, when and why it ended, who wrote it. Versioned |
| `engagement_matters` | The matters an engagement covers |
| `engagement_acceptances` | One client's acceptance: their name at the time, date, method, who accepted for them and on what authority, where the evidence is. Never changed |
| `instructions` | What a client told the firm: when, how, who spoke for them and on what authority, and the instruction it replaces. Never changed |
| `closure_requests` | One attempt to close a matter: the outcome, its status (`open`, `closed`, `cancelled`), who decided and when |
| `closure_checks` | What each check found, and the note explaining it |
| `matter_closure_cycles` | Each closing and its reopening, numbered per matter |
| `retention_rules` | How many years files of a matter type are kept after closing, or permanently, and where that period comes from. One rule per type, and one without a type for every other matter. Versioned |
| `legal_holds` | A hold on one matter: why, who placed it, and who released it, when and why. Never deleted |

`engagement_documents`, the signed letter behind an acceptance, belongs to the
`documents` module: see [documents.md](documents.md).

The migration gives every matter that was already closed a first cycle, with no
checks, because none were recorded.

## Decisions

### Engagements

- **Accepted text never changes.** Once one client accepts, the scope,
  exclusions and matters are fixed. A new scope is a new engagement naming the
  one it replaces, and must cover every open matter of it. The old one stays in
  force until every client has accepted the new one (or the last one still to
  accept leaves the matter), then becomes superseded. Both are kept.
- **Each client accepts for themselves.** Two spouses are two acceptances. The
  shown status (`draft`, `partly_accepted`, `accepted`) is worked out from the
  acceptances, so a client added to the matter later shows as outstanding.
- **An acceptance names the version it read.** If the draft changed since, the
  API answers 409.
- **One engagement, several matters, the same clients.** One of the matters
  must have every client, so nobody is asked to accept another client's work.
- **Seen only by those who can see all its matters.** Otherwise it is a 404,
  and an engagement that replaced it does not show its id. The timeline line of
  an engagement covering several matters leaves out its title and clients.

### Instructions

- **Replaced, never edited.** A changed instruction is a new one that names the
  old. Each can be replaced once. A closed matter takes no new instructions.

### Closing

    start ──> open request, checks run ──(note each open point)──> close
                    │                                                │
                    └── cancel (with a reason)     closed ──(reopen, with a reason)──> open

- **The module that owns the facts brings the check.** `workflow`, `calendar`,
  `billing` and `trust` depend on `matters`, so each registers a checker with
  `ClosureCheckRegistry@matters` in its `onLoad`. A new module does the same.

  | Check | From | Not clear when |
  | --- | --- | --- |
  | Sub-matters | `matters` | A sub-matter is open |
  | Original documents and property | `matters` | Always: the safe custody register need not hold everything the firm has, so a person must say |
  | Tasks and workflows | `workflow` | Any are unfinished |
  | Legal deadlines, Court proceedings | `calendar` | Any are open |
  | Unbilled work, Unpaid invoices | `billing` | Time, disbursements, timers, drafts or balances remain |
  | Trust money | `trust` | Trust money or unfinished trust work remains |
  | Wills, Safe custody, Estate | `estates` | A will is unsigned, an original is still held, or the estate is unfinished |

- **An open point must be explained, not removed.** A matter may properly close
  with an unpaid invoice, so each point that is not clear needs a note.
- **Checked again at the moment of closing.** If a finding changed, its note is
  dropped, the new finding is saved and the matter stays open. A checker that
  fails stops the closing.
- **Checks show counts, never amounts**, because people without the money
  permissions read them. Each finding also keeps a hidden fingerprint of what
  was open, so one deadline swapped for another, or a changed balance, still
  drops the note.
- **Each note moves the request's version**, so nobody closes on a note they
  have not read.
- **Walls apply to the checks.** Walled sub-matters, and proceedings shared with
  a walled matter, are not counted, and a clear result says so in words that
  never vary. A matter walled after it was counted hides that finding, and its
  note, from the people kept out.
- **A fixed fee must be confirmed.** It is billed as a line someone adds to an
  invoice, so the system cannot tell whether it was.
- **Nothing lands on a matter as it closes.** New tasks, workflows, deadlines,
  time, timers, disbursements, engagements and instructions lock the matter in
  the transaction that saves them, and are refused if it has closed. So are
  reopening a task or deadline, and adding or linking a court proceeding. A
  module that adds such work calls `MatterAccessService.requireOpen()`.
- **Closing has its own permission.** Staff prepare; `matters.close` closes and
  reopens. A `PATCH` that moves a matter's status to or from closed is refused.
- **Closing is not archiving.** A closed file is kept; see below.

### Keeping files

- **The firm enters its own periods.** None is built in or suggested, and each
  rule must say where its period comes from.
- **Worked out, never stored.** A file's date is its closing date plus the years
  of its type's rule, or of the rule for every other matter. Changing a rule
  therefore moves files that are already closed. A matter type with matters or a
  rule cannot be deleted, so its files cannot drop to another period. Reopening a matter stops its
  period, and closing it again starts a new one.
- **One state per file**, the first that applies: `held` (an active hold), `open`
  (not closed), `no_period`, `permanent`, `ended` (the last day has passed) or
  `keeping`.
- **Nothing is destroyed.** An ended period only puts the file on a list. Disposal
  and its approval are not built.

### Legal holds

- **A hold outranks any period.** A matter may have several, and is held until the
  last is released.
- **One matter per hold.** The plan's `legal_hold_records` would let one hold cover
  many; then a wall on one matter could hide the hold on another.
- **Anyone who manages the matter can place one; releasing needs `matters.holds`.**
- **What a hold stops:** removing a court order, obligation, filing, service record,
  party or matter of a proceeding, removing a calendar event or moving it to
  another matter, taking a signed letter off an engagement, releasing an original from safe
  custody, or removing an estate record or unlinking its matter. A proceeding is
  held if any of its matters is. The check runs inside the transaction that
  removes the record, after locking the matter, so a hold placed in the same
  instant counts. A module that removes such records calls
  `LegalHoldService.requireNotHeld()`.
- **A contact named on a held matter** cannot be deleted, only archived.
- **A held matter carries on.** New work, edits and closing are not refused.

Dates are Sydney dates, as in billing and trust.

## Endpoints

| Method and path | Permission | Notes |
| --- | --- | --- |
| `GET /api/v1/engagements?matterId=`, `GET .../:id` | `matters.view` | With matters, acceptances and `outstanding` clients |
| `POST /api/v1/engagements` | `matters.manage` | `{ matterIds, title, scope, exclusions?, replacesEngagementId? }` |
| `PATCH /api/v1/engagements/:id` | `matters.manage` | A draft only: any of `matterIds`, `title`, `scope`, `exclusions`; `version` |
| `POST /api/v1/engagements/:id/accept` | `matters.manage` | `{ clientId, acceptedOn, acceptanceMethod, acceptedByName?, authorityNote?, evidenceNote?, version }`; method is `signed`, `electronic_signature`, `email`, `in_person`, `phone` or `other` |
| `POST /api/v1/engagements/:id/finish` | `matters.manage` | `{ reason, endedOn?, version }` |
| `GET /api/v1/instructions?matterId=` | `matters.view` | Newest first, with `supersededById` |
| `POST /api/v1/instructions` | `matters.manage` | `{ matterId, clientId, givenOn, givenHow, instruction, givenByName?, authorityNote?, supersedesInstructionId? }`; how is `in_person`, `phone`, `video`, `email`, `letter` or `other` |
| `GET /api/v1/matter-closures?matterId=` | `matters.view` | `{ current, cycles }`; `current` is `{}` when nothing is under way |
| `POST /api/v1/matter-closures` | `matters.manage` | `{ matterId, outcome }`, runs the checks |
| `POST /api/v1/matter-closures/:id/recheck` | `matters.manage` | Runs them again |
| `POST /api/v1/matter-closures/:id/explain` | `matters.manage` | `{ checkKey, note, version }`; an empty note takes it back |
| `POST /api/v1/matter-closures/:id/cancel` | `matters.manage` | `{ reason }` |
| `POST /api/v1/matter-closures/:id/close` | `matters.close` | `{ version }` |
| `POST /api/v1/matters/:id/reopen` | `matters.close` | `{ reason, version? }` |
| `GET /api/v1/retention-rules`, `GET .../:id` | `setup.view` | |
| `POST /api/v1/retention-rules`, `PATCH` and `DELETE .../:id` | `setup.manage` | `{ matterTypeId?, years or permanent: true, source }`; years is 1 to 100; the type is set once |
| `GET /api/v1/matter-records?state=&page=` | `matters.view` | Closed and held matters, paged |
| `GET /api/v1/matter-records/:matterId` | `matters.view` | One matter, open or closed, with its `holds` |
| `POST /api/v1/legal-holds` | `matters.manage` | `{ matterId, reason }` |
| `POST /api/v1/legal-holds/:id/release` | `matters.holds` | `{ reason, version }` |

## Permissions

| Slug | Owner | Staff |
| --- | :---: | :---: |
| `matters.close` | yes | no |
| `matters.holds` | yes | no |

Seeded by `2026_12_24_100100_seed_matter_closing_permission` and
`2026_12_25_100100_seed_legal_hold_permission`. Before this group,
staff could close a matter by changing its status. Now they cannot unless their
role is given `matters.close`.

## Screens

Four cards on the matter page: **Engagement**, **Client instructions**,
**Closing** and **Keeping this file**. Status on the Details card offers only
Open and On hold (which is not a legal hold). Matters › Closed files lists files
by state, and Setup › Stages & fields has the periods.

## Tests

- `tests/specs/integration/matters/EngagementClosureApiSpec.cfc`: acceptance by
  each client, fixed text, replacement, instructions, each module's check,
  fixed fees, changed findings, work saved in the same instant as a closing,
  closing, reopening, permissions, walls and firm isolation.
- `tests/specs/integration/matters/RecordsApiSpec.cfc`: periods by type and for
  the rest, the last day, changed periods, several holds, each removal a hold
  stops, permissions, walls and firm isolation.
- `tests/specs/integration/documents/DocumentsApiSpec.cfc`: a signed letter keeps
  its exact version, only for that matter's documents, and stays during a hold.
- `web/src/modules/matters/__tests__/api.spec.ts`: how a file's state reads, and a
  half-written closing note
  is kept only while its finding stands.

## Known limits

- Nobody, not even the owner, is told that an open sub-matter or proceeding was
  left out because of a wall. The wording only says such matters are not counted.
- Someone with View matters but not View billing or View trust can read counts
  (unbilled entries, ledgers not at nil) in the closing checks. Never amounts.
- Changing a finished proceeding's status back to active is not refused on a
  closed matter. A proceeding may also belong to another matter that is open.

- A hold does not stop everyday changes: discarding a draft invoice, emptying a
  custom field, removing a checklist item, or taking a client, person or team
  member off a matter. The change log keeps what they were.
- Moving a matter to another type moves its file to that type's period.

## Not built yet

- Disposal of files whose period has ended, with approval (D04).
- Holds on something other than a matter, such as a contact.
- An AML/CTF step at opening: see [matters.md](matters.md).
- Closing checks a firm defines for itself.
