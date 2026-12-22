# Trust accounting (plan C05)

Group 13. The `trust` module, which depends on `core`, `setup`, `clients`
(the client a ledger is for), `matters` (the matter, its walls and its
timeline), `documents` (the written authority) and `billing` (money
arithmetic, the Sydney date, and the invoice a costs withdrawal settles).

**Not ready for real trust money.** This is a working model of a trust
account under the Legal Profession Uniform Law (NSW) Part 4.2 and the Legal
Profession Uniform General Rules 2015 Part 4.2, as we read them (NSW
legislation, version in force from 3 December 2024) together with the Law
Society of NSW external examiner checklist. Before any firm records live
trust money in it, it needs the assessment the Law Society applies to trust
accounting software, a review by a trust accounting specialist, and the
items under "Not built" below. Until then a firm's existing trust system
stays the record.

It holds:

- **Accounts**: the firm's general trust accounts, named as r 35 requires.
- **Ledgers**: one for each person for each matter (r 47), with the person's
  name and address and the matter's description.
- **Transactions**: receipts (r 36), payments by cheque or EFT only
  (s 144, r 43) and transfers between ledgers (r 46), each numbered in
  order within the account and its kind, and each split into ledger
  entries. Reversals, never edits (r 40(2)(e)).
- **Payment requests**: a payment one person prepared, waiting for another
  to authorise it.
- **Holidays**: the days the firm does not count as working days.
- **Authorities**: the written authority a payment or transfer relies on
  (rr 42 and 46), with an amount it cannot go past.
- **Reconciliations**: the monthly reconciliation of bank, cash book and
  ledgers (r 48), reviewed by a second person.
- **Statements**: a record of each trust statement given (r 52).

    payment request: pending ─authorise (someone else)─> authorised (and a payment posted)
                     pending ─reject─> rejected
    receipt / authorised payment / transfer ─> posted ─reverse─> reversed
                                                         (plus a reversing transaction)
    authority: active ─revoke─> revoked
    ledger and account: open ─close (only at nothing)─> closed
    reconciliation: prepared ─review (someone else)─> reviewed

## Tables

| Table | Holds |
| --- | --- |
| `trust_accounts` | Kind (`general` only), name, bank, BSB (`000-000`), account number, opened and closed dates, status. Unique per firm on BSB and number |
| `trust_ledgers` | The account, a ledger number unique in the account, the matter, the client (optional, SET NULL), the person's name and address, the matter's description, status |
| `trust_transactions` | Kind (`receipt`, `payment`, `transfer`), number, date, amount, form (`cash`, `cheque`, `eft`, `direct_deposit`, `other`), who it was from or to and their reference, a cheque's drawer, bank and branch, the date deposited, purpose, the authority, the invoice and office payment it settled, the transaction it reverses, status, the Idempotency-Key, who prepared and who authorised it |
| `trust_entries` | The signed amount of a transaction on each ledger: one entry for a receipt or payment, two for a transfer |
| `trust_payment_requests` | A prepared payment: the ledger, authority, invoice, amount, date, form, payee, reference and purpose, its Idempotency-Key, status (`pending`, `authorised`, `rejected`), who prepared and who decided it, a rejection's reason, and the transaction it became |
| `trust_holidays` | A day and its name, unique in the firm |
| `trust_authorities` | The ledger, the basis (`costs_bill`, `costs_instruction`, `client_direction`, `reimbursement`, `other_written`), who gave it and when, when it takes effect, the most it allows, who it may be paid to, the bill or document it rests on, the day the person was given the bill, and a revocation |
| `trust_reconciliations` | The account and month end, the bank statement balance, deposits not yet credited, payments not yet presented, any other adjustment with its explanation, the adjusted bank balance, cash book balance, ledger total, ledgers in debit, whether it balanced, who prepared and who reviewed it |
| `trust_statements` | The ledger, the period, why it was given (`completion`, `request`, `annual`, `other`), when and to whom, the opening and closing balance and how many entries it showed |

Every table has `firm_id`, and every child row uses a composite
`(x_id, firm_id)` key, so nothing can point into another firm. A
transaction's number is unique on (firm, account, kind, number), its
Idempotency-Key on (firm, key), and `reverses_id` is unique, so a
transaction can be reversed once. Amounts are `DECIMAL(19,4)` with CHECKs
(a transaction's amount is above nothing; an entry is never nothing; an
authority's limit is above nothing). The group also adds `trust` to the
`payments.method` CHECK in billing.

## Decisions

**Balances are worked out, never stored.** A ledger's balance is the sum of
its entries; the cash book balance is receipts less payments (reversals
counted against their kind); the trial balance is the sum of the ledgers.
None is kept in a column that could drift.

**Every posting holds the account's row.** A receipt, payment, transfer or
reversal locks its `trust_accounts` row (`SELECT … FOR UPDATE`) for the
whole transaction. Postings to one account therefore happen one at a time:
two payments cannot both spend the last dollar of a ledger or of an
authority, and numbers have no gaps or repeats. Closing a ledger or an
account, and taking a reconciliation's figures, take the same lock.

**A ledger never goes below nothing on our own act.** A payment or transfer
that would overdraw a ledger is refused, both now and as the ledger stood on
any day from the payment's date on, so a back-dated payment cannot overdraw
it in the past. A reversed receipt (a dishonoured
cheque) is recorded even so, because it already happened at the bank; the
answer lists the ledgers it left in debit and the screen says so. Fixing it
and any report is for the practice (s 148, s 154).

**A withdrawal needs a written authority on that ledger.** The authority
says how much may be taken, from when, and optionally to whom. Its remaining
amount and status are checked again under the lock. A bill-based authority
must name an issued invoice of the same matter, cannot be dated before the
bill, and pays that invoice only.

**Costs on a bill wait for the time to object.** A bill-based authority
records the day the person was given the bill. It takes effect the day after
7 business days have passed since then (r 42(3)(b)), cannot be given an
earlier start, and the days are counted again when a payment is prepared and
when it is authorised. If the person objects, the practice revokes the
authority: the system does not follow what comes after an objection, nor
money that becomes payable some other way (r 42(3)(c) and (d)).

**A payment takes two people.** One person with `trust.withdraw` prepares it
and another authorises it. Preparing checks everything a posting checks but
posts nothing: it takes no number, changes no balance and reserves no money.
Authorising checks it all again under the account's lock, then posts it. The
preparer can withdraw their own payment (a rejection) but not authorise it.
Transfers and reversals are still authorised by the person who posts them.

**A sole practitioner can turn that off.** The two-person rule is our
control: r 43(2) lets one authorised principal direct a payment alone. Under
Setup › Trust accounts, someone with `trust.manage` can let one person
prepare and authorise the same payment. It is off for every firm until then
and is kept in `firm_settings` as `trust.sole_authoriser`; turning it on or
off is in the change log. The payment is still prepared and then authorised,
with every other check, and the record names the same person as both. The
system does not check that the firm has only one such person: a firm with
two should leave it off.

**Deadlines for records are shown, not enforced.** A transaction shows the
day it should have been recorded by, 5 working days after its date (rr 44,
45 and 47), and whether it was entered later. A reconciliation shows the day
it was due, 15 working days after the month end (r 48(3)), and whether it was
late, and every month not yet reconciled is listed with its due day. A late
record is still accepted, because the record has to show what happened. For a
receipt the rules count from the day it was made out; we count from the day
the money was received, so ours is never the later of the two. An account is
followed from the month its records start here.

**The firm lists its holidays.** A working day, or business day, is taken to
be Monday to Friday less the days the firm lists under Setup. We found no
definition in the material we had, and public holidays are declared year by
year, so none is built in. A holiday that is not listed makes a deadline
fall early, and lets costs be withdrawn on a bill too soon.

The day counts come from the Law Society of NSW Legal Accounting Handbook
(9th edition, 2024), which sets out the rules; check them against the rules
in force before relying on them.

**Paying our own bill from trust settles the invoice.** A payment that names
an invoice records an office payment of method `trust`, allocated to that
invoice, in the same database transaction. Reversing the trust payment
reverses the office payment. Billing refuses to reverse a `trust` payment
directly, and `trust` cannot be chosen when recording an office payment.

**A reconciled month is closed.** Once an account is reconciled to a month
end, nothing can be posted to it dated on or before that day, so figures
agreed to the bank do not change afterwards.

**Corrections are new transactions.** A reversal is a transaction of the
same kind, with its own number, opposite entries and "Reversal of …" as its
purpose; the original is marked reversed. A reversal cannot itself be
reversed: record the transaction again.

**A posting and its log entry are saved together.** A receipt, payment,
transfer or reversal writes its change-log entries in the same transaction,
including those for the office payment, the prepared payment and the reversed
original. If they cannot be saved nothing is posted, and the same key can be
sent again. Accounts, ledgers, authorities, prepared payments,
reconciliations, statements, holidays and settings move no money and are
logged just after they are saved.

**Idempotency-Key on every posting.** Required (a payment is posted under the
key it was prepared with, so it posts once); a repeat answers 200 with
the first posting, so a double click or a retry posts once. A key used by
someone else, for another kind of posting or to reverse another
transaction is refused with 409. The body itself is not compared.

**Who may do what.** `trust.view` to look, `trust.receipt` to open ledgers
and receipt money, `trust.withdraw` for authorities, payments, transfers and
reversals, `trust.reconcile` for reconciliations and statements,
`trust.manage` for accounts and closing ledgers. A new firm's owner has all
of them; staff get `trust.view` only. Who in the firm is an authorised
signatory (r 43(2)) is decided by who the owner gives `trust.withdraw` to.

**Walls apply.** A ledger on a matter the user is walled off from is not
found; neither is a transaction that touches one. A ledger the user can
see still shows every entry, so its balance adds up, but the purpose of a
transfer to or from a ledger behind a wall (and of its reversal) is withheld.

## Endpoints

| Method and path | Permission | Notes |
| --- | --- | --- |
| `GET /api/v1/trust-accounts`, `GET /:id` | `trust.view` | |
| `POST /api/v1/trust-accounts` | `trust.manage` | Name must include "law practice trust account" or "a/c" |
| `PUT /api/v1/trust-accounts/:id` | `trust.manage` | Name, bank and note only; `version` |
| `POST /api/v1/trust-accounts/:id/close` | `trust.manage` | Only when every ledger is at nothing |
| `GET /api/v1/trust-ledgers` | `trust.view` | `trustAccountId`, `matterId`, `status`, `inDebit`, `nonZero`, `asOf`; paged |
| `GET /api/v1/trust-ledgers/:id` | `trust.view` | `from`, `to`: entries with running balance, balance brought forward, authorities, statements |
| `POST /api/v1/trust-ledgers` | `trust.receipt` | |
| `POST /api/v1/trust-ledgers/:id/close` | `trust.manage` | Only at nothing |
| `POST /api/v1/trust-receipts` | `trust.receipt` | Idempotency-Key; a cheque needs its drawer |
| `GET /api/v1/trust-payments`, `GET /:id` | `trust.view` | Prepared payments; `status`, `ledgerId`; paged |
| `POST /api/v1/trust-payments` | `trust.withdraw` | Prepares, does not post. Idempotency-Key; cheque or EFT; `authorityId`; optional `invoiceId` |
| `POST /api/v1/trust-payments/:id/authorise` | `trust.withdraw` | Not by the preparer, unless the firm allows it; `version`; posts, and answers with the transaction |
| `POST /api/v1/trust-payments/:id/reject` | `trust.withdraw` | `reason`, `version` |
| `POST /api/v1/trust-transfers` | `trust.withdraw` | Idempotency-Key; same account; authority on the source ledger |
| `GET /api/v1/trust-transactions`, `GET /:id` | `trust.view` | The cash books; `trustAccountId`, `ledgerId`, `kind`, `from`, `to` |
| `POST /api/v1/trust-transactions/:id/reverse` | `trust.withdraw` | Idempotency-Key; `reason`, `version` |
| `GET /api/v1/trust-authorities?ledgerId=`, `GET /:id` | `trust.view` | With `used` and `remaining` |
| `POST /api/v1/trust-authorities` | `trust.withdraw` | `billGivenOn` is required on a bill |
| `POST /api/v1/trust-authorities/:id/revoke` | `trust.withdraw` | `reason`, `version` |
| `GET /api/v1/trust-deadlines` | `trust.view` | Months still to be reconciled, with due days |
| `GET /api/v1/trust-settings` | `trust.view` | |
| `PUT /api/v1/trust-settings` | `trust.manage` | `soleAuthoriser`: true or false |
| `GET /api/v1/trust-holidays` | `trust.view` | |
| `POST /api/v1/trust-holidays`, `DELETE /:id` | `trust.manage` | `holidayOn`, `name` |
| `GET /api/v1/trust-positions` | `trust.reconcile` | `trustAccountId`, `periodEnd`: the figures, not saved |
| `GET /api/v1/trust-reconciliations`, `GET /:id` | `trust.view` | Newest first |
| `POST /api/v1/trust-reconciliations` | `trust.reconcile` | A month end that has passed; once per month |
| `POST /api/v1/trust-reconciliations/:id/review` | `trust.reconcile` | Not by the preparer; once |
| `GET /api/v1/trust-statements?ledgerId=` | `trust.view` | |
| `POST /api/v1/trust-statements` | `trust.reconcile` | Records the figures shown |
| `GET /api/v1/trust-totals` | `trust.view` | What the ledgers the user may see hold, by open account, and how many are in debit. For the dashboard; not a bank or reconciliation figure |
| `GET /api/v1/matter-trust/:matterId` | `trust.view` | A matter's ledgers and what they hold |

Errors: a bad amount or date, a missing authority, an overdraw, a cash
payment and a name without the required words are 422 with the field; a
closed ledger or account, a second reversal or review are 422; a stale
version or a second reconciliation of a month is 409; another firm's or a
walled record is 404 (or 422 when named in a body).

## Screens

- **Trust › Ledgers**: every ledger with its balance; filter by account,
  status, holding money, in debit.
- **Trust ledger page**: the person and matter, entries with a running
  balance for any period, payments waiting to be authorised, and buttons to
  receipt, prepare a payment, transfer, add or revoke an authority, record a
  statement, reverse an entry and close.
- **Trust › Cash book**: receipts, payments and transfers in number order,
  late entries marked, and every payment waiting to be authorised.
- **Trust › Reconciliations**: the month's cash book and ledger totals,
  the bank figures, balanced or not, and review by someone else; the months
  still to be reconciled and when each is due.
- **Setup › Trust accounts**: add, edit and close accounts, let one person
  authorise payments alone, and list the firm's holidays.
- **Matter page**: a Trust money card with the matter's ledgers and a
  button to open one.

## Tests

`tests/specs/integration/trust/TrustApiSpec.cfc`: the account name and BSB
rules; ledger numbering; closing a ledger or account only at nothing;
receipt numbering and a repeated key; a cheque's drawer; payments only on an
authority, by cheque or EFT, within its amount, to its payee, never
overdrawing; a payment authorised by someone other than its preparer, once,
checked again when authorised, and never after a rejection; one person doing
both only while their firm allows it; a revoked
authority; transfers and their reversal; a
dishonoured receipt leaving a ledger in debit, a repeated reversal and a
reversal of a reversal; a costs payment settling an invoice and its
reversal reopening it, only after the time to object; working days counted
past weekends and holidays; late entries and reconciliations, and months
still due; a posting undone when its log entry cannot be saved;
reconciliations balanced and not, month-end and
duplicate checks, review by someone else; statements; staff permissions;
walls, including a transfer's purpose; and another firm reaching none of it. Web: `modules/trust/__tests__`.

## Not built

Each of these is needed before real trust money, or is a decision left to
the practice:

- Controlled money (rr 61 to 64), transit money (s 140), money received
  under a power, and the statutory deposit.
- Monthly printouts and backups of the trust records (rr 38 and 41), and
  keeping them for 7 years (s 147) beyond the database itself.
- Reporting irregularities and deficiencies to the Law Society (s 154), and
  the notifications about trust accounts (rr 50 and 51).
- External examiner reports and the examiner's access.
- Presented and unpresented cheque tracking, bank statement import and
  automatic matching: unpresented payments and outstanding deposits are
  entered as totals.
- Printable receipts, cheque printing, EFT files, and statements as PDF.
- A second authoriser for a transfer or a reversal, and r 43(2)'s order of
  who may sign when a principal is not available.
- What follows when a person objects to a bill (r 42(3)(c)), and reminders
  about a deadline before it passes.
- More than one general trust account per firm is allowed but not managed
  specially; the investment of trust money is not modelled.
