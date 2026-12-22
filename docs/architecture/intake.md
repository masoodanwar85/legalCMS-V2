# Intake, conflict checks and identity (plan modules B01, B02 and part of A04)

Group 7. Lives in the `clients` module, beside contacts and clients, because
every step here ends in a contact or a client.

An enquiry is taken with its parties as typed. The firm runs a conflict check
against its own records, a lawyer decides what the matches mean, and only then
can the enquiry be accepted and converted into contacts and clients. Identity
checks (VOI) and authorities to instruct are recorded against contacts.

    open ──accept──> accepted ──convert──> converted
      │                  │
      └──decline / withdraw──> declined / withdrawn

## Tables

Migration `2026_12_16_100000_create_intake_conflicts_and_identity`. Every
table has `firm_id`, and links between firm tables use composite
`(x_id, firm_id)` keys with `ON DELETE CASCADE`, so a row can never point into
another firm and deleting a firm takes everything with it. Optional links
(practice area, matter type, staff, user, contact, client) are single-column
`SET NULL` keys, and the service checks they belong to the firm.

| Table | What it holds |
| --- | --- |
| `enquiries` | When and how it came in, a summary, practice area and matter type, who it is assigned to, an urgent date and why, status, the reason it closed, when it converted. Versioned. |
| `enquiry_parties` | Each party as typed: role (prospective client, other party, related party), person or organisation, names, date of birth, email, phone, ABN. After conversion, the contact and client it became. |
| `consultations` | Meetings about an enquiry: when, how long, with whom, notes. Versioned. |
| `conflict_checks` | One run of the searches: what was searched for (JSON), how many matches, who ran it and when, and its status (awaiting decision, decided, superseded). |
| `conflict_matches` | What the run found, as a snapshot: the party, why it matched, the name matched, a detail line, and the contact's client number and status at the time. |
| `conflict_decisions` | The lawyer's decision: no conflict, act with consent, or cannot act, with reasons, who and when. Insert-only; the newest counts. |
| `conflict_consents` | Consents recorded where the decision is "act with consent": who gave it, when, how, a reference. |
| `contact_verifications` | One identity check of a contact: date, method, the standard followed (free text), outcome, provider, who recorded it, a review date, notes. Insert-only. `IdentityReminders@clients` reminds whoever did it 30 and 7 days before `review_on` and on the day, unless a newer check exists. |
| `contact_verification_documents` | Documents seen in a check: type, issuer, **only the last four characters** of the number, expiry. |
| `contact_authorities` | A person's authority to instruct for an organisation (director, secretary, authorised officer, attorney, trustee, partner, other), with evidence and dates. Unique per firm, organisation, person and type. |

`enquiry_parties` and `contact_verification_documents` are not in the plan's
inventory; they replace lists the plan kept inside a row. `intake_answers`
(per matter type questionnaires) is postponed until matter types carry their
questions.

Permissions come from `2026_12_16_100100_seed_intake_permissions`.

## Decisions

- **Parties are not contacts until conversion.** A conflict check comes
  before the firm creates records about people it may not act for. A party
  can be linked to an existing contact of the firm instead.
- **A check is a snapshot.** The matches, and each matched contact's client
  standing, are stored with the check, so a decision can always be read
  against what the lawyer saw.
- **Changing the parties supersedes the checks** and reopens an accepted
  enquiry. A superseded check cannot be decided or consented to.
- **Linking a returning client does not supersede the check.** `link` takes only
  a contact the current check found as a likeness of that prospective client
  (not one merely related to a match), so the names searched for and what the
  lawyer saw are both unchanged. Conversion then uses that contact and its
  client. The contact's own details are not overwritten.
- **Every check needs a decision, even one that found nothing.** The search is
  only as good as the firm's records. Reasons are required unless the outcome
  is "no conflict" on a check with no matches (then "No matches found." is
  recorded).
- **Clearance** (what lets an enquiry be accepted) is: the current check has a
  decision, the newest decision is not "cannot act", and for "act with
  consent" at least one consent is recorded. The software records the
  decision; it does not decide whether a conflict exists or what the conduct
  rules require.
- **What the search looks for**, per party: the same name, former names and
  aliases, the same family name with the same first initial, the same email,
  the same phone digits (an Australian number is also tried in its +61 or 0
  form), the same ABN and organisation names that contain the name; then the
  contacts related to anything found; then parties to the firm's other
  enquiries with the same name or email. Matching is deliberately generous.
  Each record appears once per party, under the strongest reason.
- **Deciding has its own permission**, `conflicts.decide`, which the default
  staff role does not get. A firm grants it to its solicitors' role.
- **Conversion happens once.** The enquiry row is locked (`SELECT ... FOR
  UPDATE`) for the conversion, a party that already has a client is skipped,
  and a linked contact that is already a client keeps its client. Converting
  twice, or four times at once, creates each client once. Matters come from
  conversion in a later group.
- **Accepting, deciding, consenting and running a check all lock the
  enquiry**, so the parties cannot change between the check and the step.
- **Identity checks record what was done, not what is required.** Which
  standard applies, and when, depends on the matter and the firm's own
  obligations, so `standard` is free text ("ARNECC VOI Standard", "our AML/CTF
  program") and `review_on` is the firm's choice. Nothing here says a check is
  needed or sufficient. For context: AUSTRAC's reforms bring lawyers providing
  certain designated services under the AML/CTF Act from 1 July 2026, and
  conveyancing uses the ARNECC Verification of Identity Standard. Whether
  either applies to a matter is for the firm, with its adviser.
- **Document numbers are never stored in full.** The API refuses more than
  four characters rather than cutting them down, so nobody believes a full
  number was kept; the screen sends only the last four.
- **Verifications cannot be edited or deleted.** A mistake is answered by
  recording a new verification. Authorities can be removed.
- **The request field is `consentMethod` / `verificationMethod`, not
  `method`.** `method` collides with the HTTP method in `rc` (see AGENTS.md).

## Endpoints

| Method and path | Permission | Notes |
| --- | --- | --- |
| `GET /api/v1/enquiries?q=&status=&page=` | `intake.view` | Paged, newest first, with parties |
| `GET /api/v1/enquiries/:id` | `intake.view` | With parties, consultations, checks and clearance |
| `POST /api/v1/enquiries` | `intake.manage` | `{ parties[], receivedAt?, source?, summary?, practiceAreaId?, matterTypeId?, assignedStaffId?, urgentDate?, urgentNote? }` |
| `PATCH /api/v1/enquiries/:id` | `intake.manage` | Any of those, `version` |
| `POST /api/v1/enquiries/:id/check` | `intake.manage` | Runs a conflict check; 201 with the check |
| `POST /api/v1/enquiries/:id/link` | `intake.manage` | `{ partyId, contactId, version? }`: this prospective client is that contact; `contactId` 0 undoes it |
| `POST /api/v1/enquiries/:id/accept` | `intake.manage` | Needs clearance |
| `POST /api/v1/enquiries/:id/decline` | `intake.manage` | `{ outcomeReason }` required |
| `POST /api/v1/enquiries/:id/withdraw` | `intake.manage` | `{ outcomeReason? }` |
| `POST /api/v1/enquiries/:id/convert` | `intake.manage` | Contacts and clients for the prospective clients |
| `GET /api/v1/conflict-checks/:id` | `intake.view` | |
| `POST /api/v1/conflict-checks/:id/decide` | `conflicts.decide` | `{ outcome, reasons }` |
| `POST /api/v1/conflict-checks/:id/consent` | `intake.manage` | `{ givenBy, givenOn, consentMethod, reference?, notes? }` |
| `GET/PATCH/DELETE /api/v1/consultations/:id`, `POST /api/v1/consultations` | `intake.view` / `intake.manage` | `{ enquiryId, heldAt, durationMinutes?, staffId?, notes? }` |
| `GET /api/v1/contact-verifications?contactId=`, `GET .../:id` | `identity.view` | |
| `POST /api/v1/contact-verifications` | `identity.manage` | `{ contactId, verifiedOn, verificationMethod, outcome, standard?, provider?, staffId?, reviewOn?, notes?, documents?[] }` |
| `GET /api/v1/contact-authorities?contactId=`, `GET .../:id` | `identity.view` | Either side |
| `POST /api/v1/contact-authorities`, `DELETE .../:id` | `identity.manage` | `{ organisationContactId, personContactId, authorityType, evidence?, validFrom?, validTo? }` |

There is no delete for enquiries or checks: a declined enquiry is still
evidence for later conflict checks.

## Permissions

| Slug | Owner | Staff |
| --- | :---: | :---: |
| `intake.view`, `intake.manage` | yes | yes |
| `conflicts.decide` | yes | no |
| `identity.view`, `identity.manage` | yes | yes |

## Tests

`tests/specs/integration/clients/IntakeApiSpec.cfc` (19 specs): taking an
enquiry and its validation; matches by name, phone (+61 form), relationship
and an earlier enquiry, with another firm's identical contact not found; a
decision needed when nothing matched; parties changing supersede the check
and reopen the enquiry; reasons and consent required where they apply;
"cannot act" blocks acceptance; staff cannot decide; decline needs a reason;
conversion once, under four concurrent requests, reusing a linked client;
linking a returning client to a match, undoing it, and what cannot be linked;
consultations; firm isolation; VOI keeping only the last four characters and
refusing a future date; authorities once, within the firm, and refused by the
database across firms; and firm deletion taking every intake table with it.

`web/src/modules/clients/__tests__/intake.spec.ts`: the current check, match
grouping, reason labels, who may already be in the records, links dropped when
a party is retyped, the next step shown on an enquiry, and last-four.

## Screens

- **Enquiries** (`/enquiries`): a paged list with search and status filter.
- **An enquiry** (`/enquiries/new`, `/enquiries/:id`): details and the parties
  editor; the conflict check with matches grouped by party, a button to say a
  prospective client is the match, a warning while that is unanswered, the decision
  history and the decision form (for those with `conflicts.decide`), consents
  where needed; Accept (enabled only when cleared), Convert, Decline and
  Withdrawn; consultations; and, once converted, links to the new clients. A
  line at the top says what the enquiry is waiting for.
- **Identity panel** on a contact's page: identity checks with their
  documents, a form to record one (the document number box keeps only the
  last four), and who may instruct for an organisation, or what a person may
  instruct for.

## Not built yet

- `intake_answers`: per matter type intake questions.
- Creating the matter on conversion (the matters group).
- Reminders for urgent dates.
- Web intake forms for the public.
