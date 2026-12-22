# Wills, probate and estates (plan modules E01, E02 and E03)

The `estates` module, delivered as group 15. It records wills and the original
documents the firm holds for people, and, after someone has died, the estate:
probate, what was owned and owed, who is entitled, and the estate's own money.

It records and does arithmetic. It does not decide law: whether a will is valid
or properly signed, who takes when there is no will, what notice or waiting
period applies, and how the abatement of gifts works are left to the lawyer. No
period, rate or form is built in.

## Tables

Every table has `firm_id`. Names of people are kept as typed beside an optional
contact, so a record reads the same if the contact is later renamed or deleted.

| Table | Holds |
| --- | --- |
| `wills` | One person's will or codicil on one matter: background, wishes, its status (`draft`, `approved`, `signed`, `retired`), the approval, the signing and the retirement. Versioned |
| `will_appointments`, `will_gifts`, `will_residue_shares` | The lists a will is made of. Saved whole, under the will's version. Shares are whole-number fractions |
| `custody_records` | One original document held: whose, where, received when and from whom, and its release. Versioned |
| `estates` | The person who died, when, and which will there is, if known. Versioned |
| `estate_matters` | The matters working on an estate. A matter has at most one |
| `probate_applications`, `probate_requisitions`, `probate_grants` | Each application and its outcome, what the court asked and was answered, and each grant, with or without an application here |
| `estate_assets`, `estate_valuations` | What was owned, and every value given for it. Valuations are only added |
| `estate_liabilities` | What is owed: `claimed`, `accepted` or `rejected` |
| `estate_entitlements` | Who is entitled to what, where that comes from, and who checked it |
| `estate_distribution_plans`, `estate_distribution_lines` | A plan to pay beneficiaries, what it holds back, and an amount for each |
| `estate_journals`, `estate_journal_lines` | The estate's account in double entry. Never edited except to mark one reversed |

The plan's separate tables for realisations, income, expenses and distributions
are kinds of journal instead, so one amount is never stored twice.

## Decisions

### Wills

- **One person, one will.** Two spouses on one matter are two wills.
- **Approved text never changes.** It goes back to draft, which drops the
  approval. Only an approved will can be recorded as signed.
- **Approval checks sums and gaps.** The shares must make exactly one whole, in
  whole-number arithmetic (three of 33/100 do not), and a condition must say
  what happens if it is not met. A will with no executor or no residue needs
  the approver's note.
- **Signing a will does not retire an older one.** That is a legal question, so
  a person does it. A will can be retired after its matter closes.

### A will's document

- **Filled through the documents module.** `WillMergeFields` registers the
  `will.` fields with `MergeFields@documents`, and `POST /wills/:id/generate`
  hands over their values. The snapshot keeps the will's id and version.
- **Needs `documents.manage` and `estates.view`.** The result is an ordinary
  document of the matter, read with `documents.view`.
- **From a draft or approved will only**, at the version on screen. A fresh copy
  of a signed will could be taken for the original.
- **The background notes have no field.** They are instructions, not wording.
- **No wording is built in**, and nothing checks that a template uses every
  answer. The lawyer reads the result.

### The signed copy

`wills.signed_document_version_id`: one exact version of a document on the
will's matter, as with an engagement's signed letter. Only once the signing is
recorded; changing it is refused during a legal hold.

### A court's requisition

Its respond-by day can become a legal deadline on one of the estate's matters,
through `DeadlineService.add()` in the same transaction, linked by
`probate_requisitions.deadline_id`. It is unverified until a second person
checks it, like any deadline. While it is open it follows the requisition in
the same transaction: answered marks it met, a new respond-by day moves it (and
drops its verification), no day vacates it. Done with `estates.manage`, since
the deadline was added by someone with `calendar.manage`.

### Safe custody

- **Released once, on a recorded authority**, and never during a legal hold. A
  release is allowed on a closed matter, because that is when most happen.
- Receiving a document needs an open matter.

### Estates and probate

- **An estate needs no will here.** It may have been made elsewhere, or there
  may be none.
- **Seen only by those who see all its matters**, as an engagement is. Anything
  else is a 404. A will on a matter hidden from the user is not shown to exist.
- **One open matter is enough to work on it.** When every matter is closed, the
  estate takes no changes.
- **A grant can be recorded without an application**, because someone else may
  have obtained it. With one, it marks the application granted.
- **Timelines never give amounts**, and once an estate has several matters they
  say only that its record changed, because people kept out of one matter read
  the timeline of another.

### The estate account

- **Not trust accounting.** It covers the whole estate wherever the money is.
  Money in the firm's trust account is recorded there as well.
- **Posted once, all or nothing.** Every posting sends an `Idempotency-Key`. The
  journal, its lines and the change log are saved in one transaction, with the
  estate locked. The same key for a different entry is refused (409).
- **Mistakes are reversed**, which needs `estates.approve`. A reversal cannot
  itself be reversed.
- **Cash is never overdrawn**, on the day of a payment or any day after it. Only
  a reversal can do that, because it records something that happened.
- **A beneficiary is paid only on a line of the approved plan**, only once their
  entitlement has been checked, and never beyond

  ```
  available = cash - debts not yet paid or rejected - the plan's reserve
  ```

  That is worked out when the plan is approved and again at every payment, so a
  debt found later stops the next payment. Any change to an entitlement drops
  its check.
- **One approved plan at a time.** Approving another supersedes it, and what it
  had not paid lapses.
- **An asset is sold or collected once, whole.** To sell part, record it as two
  assets.

### The printed account

`EstateAccountPrint` works out what it says, `EstateAccountPage` lays it out
(sharing `PrintedPage` and `Letterhead` with invoices), and the documents
module's `PdfWriter` makes the PDF. Nothing is stored.

- **One read of the standing entries gives every total**, so the page always adds
  up. A reversed entry and its reversal cancel out and are both left out.
- **As it stands today only.** Debts and their rejection are not dated, so an
  earlier day could not be shown truthfully.
- **One beneficiary's copy** gives the others' payments as one total. Their
  entitlements are joined by contact, never by a typed name: a parent and child
  may share one.
- It claims to meet no legal requirement.

### Closing a matter

Three checks: **Wills** (any unsigned), **Safe custody** (any original still
held) and **Estate** (applications, requisitions, assets, debts or money
unfinished). They give counts, never amounts.

## Endpoints

| Endpoint | Permission |
| --- | --- |
| `GET /api/v1/wills`, `/custody-records`, `/estates` (`?q=&status=&matterId=&page=`) and `/:id` | `estates.view` |
| `POST /wills`, `PATCH /wills/:id`, `POST .../redraft`, `.../sign`, `.../retire` | `estates.manage` |
| `POST /wills/:id/approve` | `estates.approve` |
| `POST /wills/:id/generate` | `documents.manage` and `estates.view` |
| `POST /wills/:id/original` | `estates.manage` and `documents.view` |
| `POST /probate-requisitions/:id/deadline` | `estates.manage` and `calendar.manage` |
| `POST /custody-records`, `PATCH .../:id`, `POST .../:id/release` | `estates.manage` |
| `POST /estates`, `PATCH .../:id`, `POST .../:id/link`, `.../unlink` | `estates.manage` |
| `POST` and `PATCH /probate-applications` (`/lodge`, `/decide`), `/probate-requisitions` (`/answer`), `/probate-grants` | `estates.manage` |
| `POST`, `PATCH`, `DELETE /estate-assets` (`/value`), `/estate-liabilities`, `/estate-entitlements` | `estates.manage` |
| `POST /estate-assets/:id/transfer`, `/estate-entitlements/:id/verify` | `estates.approve` |
| `POST` and `PATCH /estate-distribution-plans`, `POST .../:id/discard` | `estates.manage` |
| `POST /estate-distribution-plans/:id/approve` | `estates.approve` |
| `GET /estate-account-pdfs/:id` (`?entitlementId=` for one beneficiary's copy) | `estates.view` |
| `POST /estate-journals` | `estates.manage` |
| `POST /estate-journals/:id/reverse` | `estates.approve` |

`GET /estates/:id` answers with everything on the estate. The fields of each
request are in the comment at the top of its handler. Every change to an
existing record needs `version`, except link, unlink, value, transfer and
remove.

The starting staff role has `estates.view` and `estates.manage`.

## Screens

**Wills & estates** in the menu: Wills, Safe custody and Estates. Each is started
from the **Wills and estate** card on a matter. The forms are data
(`forms.ts`, `estateForms.ts`, `custody.ts`) drawn by one `FormDialog`.

## Tests

`tests/specs/integration/estates/EstatesApiSpec.cfc` and
`web/src/modules/estates/__tests__/estates.spec.ts`.

## Known limits

- **The approver may be the person who prepared it.** A sole practitioner has
  nobody else. Give `estates.approve` to the right people.
- **Rejecting or lowering a debt needs only `estates.manage`**, and it frees
  money for a plan already approved. The change log records it.
- **An asset handed over as it is does not look at debts or the plan.** The form
  says what is still owed; approving it is the control.
- A matter that works on a hidden estate cannot be given another. The refusal
  (409) tells someone who sees that matter that a hidden estate exists.
- Someone who cannot see an estate's will can still replace it with another.
- Names typed without a contact are not found by a conflict check.

## Not built yet

- Filling in the beneficiaries from a will.
- Court forms, online lodgement, tax, and calculating interest or commission.
