# Review of the ChatGPT plan against what we have built

Written 15 December 2026, after Group 4. Each item says what the plan says,
what we have, and what to do. Items marked **Decision** need Masood's call.

**Status, 15 December 2026:** items 2, 3, 5 and 6 are now rules
(`docs/architecture/overview.md`, `.claude/rules/migrations.md`); 7 and the
field-error and stale-edit parts of 8 are built into Groups 1 to 4. Item 6
does not apply to `api_tokens`: a super admin's token is bound to a firm the
super admin does not belong to, so a composite key would refuse it, and
`ApiTokenService` already checks the pairing. Item 4 is built: offices, departments, job titles, staff and
practising certificates are in Core ([staff.md](../architecture/staff.md)).
Item 5 changed when tested: RESTRICT between firm-owned tables breaks deleting a
firm, so "in use" is enforced by services instead. Item 1 is decided (wills and estates first). Still open: 9 and the command and idempotency parts of 8 (with the first
module that needs them), 10 (before a pilot).

## Where the plan and our build disagree

### 1. What the first product is (**Decided: wills and estates add-on**)

Masood chose on 15 December 2026: after documents, build wills, probate and
estate administration; billing and trust follow later.

The plan's MVP is an **NSW wills and estates add-on** that runs beside a firm's
existing practice system (LEAP, Smokeball and so on). Billing and trust stay in
that system; ours adds intake, will instructions, templates, execution and
custody, then probate AI, then estate administration.

Our agreed order builds a **full practice system**: setup data, contacts,
clients, intake and conflicts, matters, workflow, calendar and court, documents,
billing, trust.

Both start with the same foundation, so nothing changes until after documents.
Recommendation: keep our order through documents, then decide whether billing
and trust come next or the estates work does.

### 2. Trust accounting is its own module, not part of billing

`overview.md` puts the trust ledger inside `billing`. The plan treats trust as an
independent regulated engine (C05): its own accounts, ledgers, journals and
three-way reconciliation, not dependent on billing, and not used for real money
until the Law Society assessment and a specialist review. Billing only asks it
for an authorised trust-to-office transfer.

Change: a separate `trust` module, built after billing. Office accounting (C06)
stays in Xero or MYOB through an integration, as the plan suggests.

### 3. Fifty modules is too many code modules

The plan lists 50 modules. As code modules that is 50 `ModuleConfig.cfc` files,
50 permission sets and 50 route registrations for one developer. Keep them as
areas of work and group them into about a dozen code modules (table in
README.md). New code modules compared with `overview.md`: `setup` and `trust`.

### 4. Staff are not users

We have `users` (people who sign in). The plan's A02 separates **staff**: fee
earners, practising certificates, billing rates, offices and departments. A
staff member may have no login, and a barrister on a matter is not staff.
Matters, time and billing point at staff, not users.

Change: add `staff` (linked to an optional user) in the setup data group,
before contacts and matters.

### 5. Deleting a firm cascades; legal history must not

Every firm-owned table so far uses `ON DELETE CASCADE` from `firms`, and test
teardown (`DELETE FROM firms WHERE slug LIKE 'zzt-%'`) depends on it. The plan
says financial and legal history must use RESTRICT and never cascade.

Proposal: keep the cascade from `firms` only, since deleting a firm is a
deliberate platform purge, and use RESTRICT between business tables (a contact
used on a matter cannot be deleted; a posted invoice cannot be deleted).
Records are closed, archived or reversed, not deleted. Write this into
`.claude/rules/` for migrations before Group 5.

### 6. Foreign keys should include `firm_id`

The plan adds `UNIQUE (firm_id, id)` on each firm-owned table and foreign keys
on `(firm_id, x_id)`, so the database itself refuses a matter in firm A that
points at a client in firm B. Today that is only enforced in repositories.

Change: adopt it from Group 5 for every table that points at another
firm-owned table. Cheap now, painful to retrofit.

### 7. Firm defaults are American

`firms.timezone` defaults to `UTC` and `locale` to `en_US`. For an Australian
product, default to `Australia/Sydney` and `en_AU`. Keep storing timestamps in
UTC, but store a court or legal deadline as a **local date plus timezone**, as
the plan says: a deadline is a date in Sydney, not an instant.

### 8. API gaps the next groups will hit

- **Field errors.** Our error body is `{ code, message }`. Contact and matter
  forms need per-field errors: add `fieldErrors` for 422 responses in Group 5.
- **Commands, not status edits.** Activate, approve, issue, post and close are
  their own endpoints (`POST /matters/{id}/activate`), not a `PATCH` of status.
- **Idempotency keys** for writes that must not happen twice: converting an
  enquiry to a matter, issuing an invoice, any trust posting.
- **Stale edits.** A version check on update so two people editing one contact
  do not overwrite each other silently.

### 9. Audit must be in the same transaction for money

Our change log is written after the change and "never fails the request". That
is fine for ordinary edits. For financial postings the plan (and our new
`AGENTS.md` rule) needs the audit entry in the same transaction as the posting.

### 10. Sign-in security before real client data

The plan asks for MFA. We have none yet, and the Vue app keeps its token in
`sessionStorage`. Before any pilot firm loads real client data: add MFA and a
short idle timeout. Not urgent for the next groups.

## Where the plan itself is weak

- **The module specs are one paragraph each.** Each has a rule, a table list
  and one acceptance test. Every group still needs a proper spec (fields,
  endpoints, screens, permissions, tests) before coding, as the plan itself
  says in each file's "Implementation gate".
- **"About 500 tables"** is a candidate list, not a schema. Build only what each
  group needs.
- **The legal content is unverified.** The pack says so itself: NSW trust rules
  (Uniform General Rules), conduct rules, AML/CTF obligations for lawyers and
  retention periods all need checking with a qualified adviser before they
  become code. Our `AGENTS.md` now forbids inventing them.
- **The estimates are stale.** 43 weeks assumed nothing was built. Groups 1 to 4
  already cover roughly its phase 1.
- **Pricing and competitor details** are guesses and are not needed to build.

## Suggested next group (Group 5: setup data)

From A02 and A06, with items 4 to 8 above applied:

- `staff` (optional `user_id`), practising certificates, offices, departments
- `jurisdictions`, `practice_areas`, `matter_types`, `matter_subtypes`
- `number_sequences` with a spec that two concurrent requests never get the
  same matter or client number
- firm defaults switched to Australia/Sydney and en_AU

Contacts and clients (A04, A05) follow as Group 6, using the plan's rule that
joint clients such as spouses stay two separate contacts.
