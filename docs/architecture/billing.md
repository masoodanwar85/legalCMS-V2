# Billing: costs, time, disbursements, invoices and payments (plan C01 to C04)

Group 12. The `billing` module, which depends on `core`, `setup` (numbering),
`clients` (the bill-to client and its value reader), `matters` (the matter,
its walls and its timeline) and `documents` (receipts attached to a
disbursement).

It holds:

- **Costs** (C01): each staff member's hourly rate over time, the charging
  rule of a matter (hourly, fixed fee or no charge), cost estimates, records
  of costs disclosure and costs agreements.
- **Time** (C02): time entries priced when recorded, a running timer per
  person, and adjustments and write-offs that never edit the original.
- **Disbursements** (C03): outlays on a matter with GST, who paid them and
  their receipts.
- **Invoices and payments** (C04): draft invoices built from unbilled time
  and disbursements, issue under a number, credit notes, payments and their
  allocation to invoices.

    time entry / disbursement: unbilled ─charge─> on a draft ─issue─> billed
                               unbilled ─write off─> written off
    invoice: draft ─issue (Idempotency-Key)─> issued ─(payments, credits)─> paid off
             a draft can be discarded; an issued invoice is never changed or deleted
    payment: recorded (Idempotency-Key) ─allocate─> to issued invoices ─reverse─> reversed

**Trust money is not here.** Money held in trust, and any payment out of
trust, is the `trust` module ([trust.md](trust.md)). A disbursement paid
from trust or by the client is recorded for the matter's history but is
never charged on an invoice. When legal costs are paid from trust against
an invoice, the trust module records an office payment of method `trust`
for it; that payment cannot be chosen here or reversed here, only by
reversing the trust payment.

## Tables

| Table | Holds |
| --- | --- |
| `staff_billing_rates` | A staff member's hourly rate (ex GST) from a date. A new rate starts a new row; history is kept, so time already recorded keeps its price |
| `charging_rules` | A matter's basis from a date: `hourly` (optionally at a set rate), `fixed_fee` (with the amount) or `no_charge`, and the billing unit in minutes |
| `cost_estimates` | Numbered per matter, with the amount and its basis; the latest one is compared with what has been billed |
| `cost_disclosures` | When and how costs were disclosed (`letter`, `email`, `in_person`, `other`), to whom, the estimate it gave and the document that holds it |
| `cost_agreements` | Draft, then signed on a date; signing one supersedes the matter's earlier ones. Its document is linked, not stored here |
| `time_entries` | Who, which matter, the work date, minutes worked and chargeable minutes, the rate and amount fixed when recorded, the rule used, and a write-off with its reason |
| `timer_sessions` | A running timer; at most one running per staff member (a unique index on the running rows) |
| `time_adjustments` | A change to an entry's charge, up or down, with the reason and who made it. The entry's billable amount is its amount plus its adjustments |
| `disbursements` | Date, description, supplier, amount ex GST, GST, tax code (`gst`, `gst_free`), who paid it (`firm`, `trust`, `client`) and a write-off |
| `disbursement_documents` | Receipts: documents of the same matter |
| `invoices` | The matter, the client billed, status (`draft`, `issued`), number, dates, and, once issued, its frozen totals ex GST, GST and total, and the Idempotency-Key of the issue |
| `invoice_lines` | Each line: kind (`time`, `disbursement`, `fee`, `other`), description, quantity, amount ex GST, GST |
| `invoice_time_allocations`, `invoice_disbursement_allocations` | Which entry or disbursement a line charges. Each entry or disbursement can be on one invoice only (a unique key) |
| `payments` | Money received: date, method, amount, the payer's reference, the Idempotency-Key, and a reversal with its reason |
| `payment_allocations` | How much of a payment went to which invoice |
| `credit_notes` | Numbered credits against an issued invoice, with the GST part and the reason |
| `invoice_settings` | One row per firm: the name, ABN, heading, payment details and closing text printed on its invoices |
| `invoice_emails` | Each time an invoice was emailed: to whom, the message, whether it went (`sending`, `sent`, `failed`, `logged`), the stored PDF and the Idempotency-Key |

Every table has `firm_id`, and every child row uses a composite
`(x_id, firm_id)` key, so it can never point into another firm. Links to a
document, estimate, client, rule or rate are SET NULL. Money is
`DECIMAL(19,4)`; the API carries it as a string with two decimals, and all
arithmetic is done in `BigDecimal` (`Money.cfc`), never in floating point.

## Decisions

**Balances are worked out, never stored.** What an invoice still owes is
its total less its payment allocations and credit notes, read when asked.
What a payment has left to allocate is its amount less its allocations. A
matter's unbilled time and disbursements, billed total and outstanding total
are summed when the matter's billing card is opened.

**Every money change is its own command.** Write-off, adjust, charge,
issue, credit, allocate and reverse are separate endpoints, each logged in
the change log and on the matter's timeline. Nothing financial is deleted:
an issued invoice is credited, a payment is reversed, time is written off.
Only a draft invoice can be discarded, and that releases what it charged.

**A posting and its log entry are saved together.** Issuing, crediting, and
recording, allocating or reversing a payment write their change-log entry in
the same transaction, so if one cannot be saved neither is. Drafts, time,
disbursements, rates and costs documents are logged just after they are saved.

**Prices are fixed when time is recorded.** The rule in effect on the work
date decides: no charge or a fixed fee records the time at $0; otherwise
the rule's rate, else the staff member's rate on that date. Chargeable
minutes are rounded up to the billing unit (6 minutes unless the rule or
`BILLING_UNIT_MINUTES` says otherwise). A later rate change leaves recorded
time alone. Time cannot be recorded for a future date. Once an entry has an
adjustment it can no longer be repriced, only adjusted again.

**Issuing and payments are idempotent.** `POST /invoices/:id/issue` and
`POST /payments` require an `Idempotency-Key` header (at most 100
characters; without one the request is refused with 422 and nothing is
done). Sending the same key
again returns the first result (200, `repeated`), so a double click or a
retried request never issues twice or records a payment twice. The invoice
number is taken from the `invoice` sequence (`INV000001`) only when issuing,
after the version and the total are checked, so a refused issue leaves no
gap. Credit notes do not take a key yet.

**An invoice is emailed once per key, and kept as sent.** `POST
/invoices/:id/email` needs an `Idempotency-Key` too. The row is saved as
`sending` before the mail server is called and marked after, so a crash in
between shows as "not confirmed" and is never sent again by itself. A refused
send is `failed` (still 201: the attempt is on record), and is tried again with
a new key. The PDF is stored with the row, because the firm's details and what
is paid can change after. In development without SMTP the status is `logged`.

**The firm writes the wording.** `InvoicePage` prints what the invoice holds and
what the firm entered in its invoice details; the heading is "Invoice" until the
firm changes it. Changing those details needs `firm.settings.manage`, because
the bank account clients pay into is one of them.

**Chosen work makes a draft or nothing.** `POST /invoices` takes `timeEntryIds`
and `disbursementIds`; if one cannot be billed the draft is not made.

**Allocation is checked under a lock.** Allocating a payment locks the
payment, then the invoice, and refuses more than either has left. Credits
lock the invoice the same way. Numbering estimates locks the matter row, so
two people cannot take the same number.

**GST.** The rate is `BILLING_GST_RATE`, default 10 (GST Act s 9-70). GST
on a credit note is in the same proportion as the invoice's. A disbursement
marked `gst_free` must carry no GST.

**Walls apply.** Anything on a matter the user cannot see is a 404. A
payment allocated to an invoice on such a matter is left out of their list
and is a 404 for them, so they cannot read, allocate or reverse it either. A
timer whose matter was walled off after it started shows only that it is
running, and stopping it records nothing.

**A timer can always be stopped.** If its matter has closed, or a wall went
up, stopping it ends the timer, records no time and says so (422), so a new
timer can be started.

**A charge moves the entry's version.** Putting time or a disbursement on
a draft locks it and moves its version, so a write-off, adjustment or edit
made from a screen read before the charge is refused as stale.

**State refusals are 422.** "Already issued", "already reversed" and
similar answer 422 `invalid`, as intake and conflict refusals do elsewhere
in the API; a stale version is 409.

## Not built, and not verified

These are left out on purpose. The plan's legal requirements were not
checked against the legislation, so nothing here claims to meet them:

- The content of a bill under the Legal Profession Uniform Law (NSW),
  including the notice of the client's rights, and the content of a tax
  invoice. The invoice holds the parts most bills need, but a lawyer must
  check the layout before it is sent to a client.
- Whether a costs disclosure or agreement was required, or adequate. The
  module records what was done; it does not judge it.
- A credit note as a PDF, and telling when an emailed invoice bounced.
- An emailed invoice in the matter's communications list. It is on the matter's
  timeline and on the invoice.
- Part of a time entry on one invoice and the rest on another.
- Refunds of an overpayment, interest on unpaid costs, and statements.
- Choosing whose timer to start: a timer is always the user's own staff
  record.

## Endpoints

| Method and path | Permission | Does |
| --- | --- | --- |
| `GET /billing-rates[?staffId=]`, `POST /billing-rates` | `billing.view`, `billing.rates` | Rates with staff names; a new rate from a date |
| `GET /charging-rules?matterId=`, `POST /charging-rules` | `billing.view`, `billing.manage` | A matter's rules |
| `GET /cost-estimates?matterId=`, `POST /cost-estimates` | `billing.view`, `billing.manage` | Numbered estimates |
| `GET /cost-disclosures?matterId=`, `POST /cost-disclosures` | `billing.view`, `billing.manage` | Disclosure records |
| `GET/POST/PATCH /cost-agreements…`, `POST /cost-agreements/:id/sign` | `billing.view`, `billing.manage` | Draft, change while draft, sign with `{ signedOn, version }` |
| `GET /time-entries[?matterId=&staffId=&mine=&state=&from=&to=]`, `GET /time-entries/:id` | `billing.view` | With adjustments and state |
| `POST /time-entries`, `PATCH /time-entries/:id` | `billing.manage` | Record or change unbilled time |
| `POST /time-entries/:id/writeoff`, `/adjust` | `billing.manage` | `{ reason, version }`; `{ amountChange, reason, version }` |
| `GET /timers`, `POST /timers`, `POST /timers/:id/stop` | `billing.manage` | The user's running timer (`{}` if none); start; stop records the time |
| `GET/POST/PATCH /disbursements…`, `/disbursements/:id/writeoff`, `/attach` | `billing.view`, `billing.manage` | Disbursements and their receipts |
| `GET /invoices[?matterId=&status=&unpaid=]`, `GET /invoices/:id` | `billing.view` | With lines, payments, credits and what is owed |
| `POST /invoices`, `PATCH /invoices/:id`, `DELETE /invoices/:id` | `billing.manage` | A draft (`includeUnbilled` fills it, or `timeEntryIds` and `disbursementIds` choose); change or discard a draft |
| `POST /invoices/:id/charge`, `/line`, `/dropline` | `billing.manage` | `{ timeEntryIds, disbursementIds }`; a fee or other line; remove a line |
| `POST /invoices/:id/issue` | `billing.issue` | `Idempotency-Key` header, `{ version, dueOn? }`; issued today |
| `POST /invoices/:id/credit` | `billing.issue` | `{ amount, reason }`: a credit note, 201 |
| `GET /invoice-pdfs/:id` | `billing.view` | The invoice as a PDF, made when asked |
| `GET /invoice-email-drafts/:id` | `billing.issue` | What an email of the invoice would say, and to whom |
| `POST /invoices/:id/email` | `billing.issue` | `Idempotency-Key` header, `{ to, cc?, subject, body }`: 201 with the email and its status |
| `GET /invoice-email-files/:id` | `billing.view` | The PDF an email carried |
| `GET /invoice-settings`, `PATCH /invoice-settings` | `billing.view`, `firm.settings.manage` | What the firm prints on its invoices |
| `GET /invoice-totals` | `billing.view` | What the unpaid invoices the user may see add up to, and the overdue part (due before today). For the dashboard |
| `GET /payments[?status=&unallocated=]`, `GET /payments/:id`, `POST /payments` | `billing.view`, `billing.payments` | `Idempotency-Key` header on create |
| `POST /payments/:id/allocate`, `/reverse` | `billing.payments` | `{ invoiceId, amount }`; `{ reason, version }` |
| `GET /matter-billing/:matterId` | `billing.view` | The matter's totals, latest estimate and current agreement |

Errors: a bad amount, a future date, a missing rate, charging trust-paid
or fixed-fee work, or more than is owed are 422 with the field named; a
stale version, an entry already on an invoice, a second running timer or a
reused key on another invoice are 409; another firm's or a walled record
404.

Request fields: a payment's method is `paymentMethod` (`eft`, `card`,
`cheque`, `cash`, `other`) and a disclosure's is `disclosureMethod`, never
`method`, which ColdBox keeps for the HTTP method.

## Permissions

| Slug | Owner | Staff |
| --- | :---: | :---: |
| `billing.view` | ✓ | ✓ |
| `billing.manage` | ✓ | ✓ |
| `billing.issue` | ✓ | |
| `billing.payments` | ✓ | |
| `billing.rates` | ✓ | |

The owner can give issuing, payments and rates to a role, such as accounts.

## Screens

- **Matter page, Billing card**: unbilled, billed and owed totals and the
  estimate used; record time, add a disbursement, correct, adjust or write off
  unbilled time, draft an invoice from the work chosen; the matter's time,
  disbursements and invoices.
- **Matter page, Costs card**: charging rules, estimates, disclosures and
  agreements, and signing an agreement.
- **Billing › My time** (`/billing/time`): the running timer and the user's
  time.
- **Billing › Invoices** (`/billing/invoices`) and an **invoice page**: lines,
  charging more, issuing, the PDF, emailing it, credits and payments.
- **Billing › Payments** (`/billing/payments`): record and allocate payments,
  and reverse one.
- **Setup › Billing rates** (`/setup/billing-rates`).
- **Setup › Invoice details** (`/setup/invoice-details`).
- **Setup › Numbering** shows the invoice and credit note sequences.

## Settings

| `.env` | Default | Meaning |
| --- | --- | --- |
| `BILLING_GST_RATE` | 10 | GST percent |
| `BILLING_UNIT_MINUTES` | 6 | Billing unit when a rule does not set one |
| `BILLING_PAYMENT_TERMS_DAYS` | 30 | Days to the due date when issuing without one |

## Tests

`tests/specs/integration/billing/BillingApiSpec.cfc`:

- rates keep history; a new rate leaves time already recorded unchanged;
- pricing by rule and rate, rounding to the unit, fixed fee and no charge;
- refusals: future dates, no rate, bad amounts, stale versions, walls;
- adjust and write-off never edit the entry;
- one running timer per person; stop records the time;
- disbursement GST; trust-paid ones cannot be charged;
- an entry on one draft cannot be charged on another (409);
- issue needs a key; the same key again returns the same invoice, another
  key is refused, and a refused issue takes no number;
- a credit note's GST is proportional;
- payments: a key is required, a repeated key, allocation limits, reversal;
- a posting whose log entry cannot be saved is undone, and can be sent again;
- walls hide a matter's invoices, payments and totals from the person
  walled off;
- time on a draft cannot be written off;
- chosen work goes on a draft, or no draft is made;
- the PDF escapes what it prints and marks a draft; an email goes once per key,
  keeps its PDF, and a failed one is never called sent;
- another firm cannot read or change any of it: invoices, time, timers,
  disbursements, agreements, rules, rates and payments.

The web helpers are tested in `web/src/modules/billing/__tests__/api.spec.ts`.
