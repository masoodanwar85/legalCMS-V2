# Billing

Recording time and costs on a matter, sending invoices, and recording what
clients pay into the **office** account. Money held in trust is
[separate](trust.md).

> **Check the bill before you send it.** The software does not check that a bill
> meets the Legal Profession Uniform Law or tax invoice rules, or whether costs
> disclosure was needed or adequate.

**Permissions:** View billing and Manage billing cover time, disbursements,
costs and draft invoices, and downloading an invoice as a PDF. **Issue
invoices** (which also covers emailing them), **Record payments** and **Set
billing rates** are separate, and the starting staff role does not have them.
**Manage firm settings** is needed to change the invoice details.

## Screens

| Screen | What it shows |
| --- | --- |
| Matter page › Money › Billing card | What is unbilled, billed and owing, and the matter's time, disbursements and invoices |
| Matter page › Money › Costs card | How the matter is charged, estimates, disclosures and agreements |
| Billing › My time | Your timer and the time you recorded |
| Billing › Invoices | All invoices: owing, issued, drafts or all |
| An invoice's page | Its lines, totals, credits, payments and the emails that carried it |
| Billing › Payments | Money received, and what is not yet put against an invoice |
| Settings › Billing rates | Each person's hourly rate |
| Settings › Invoice details | What is printed on every invoice: the firm's name, ABN, how to pay |

## Set what your invoices say

1. Open Settings › Invoice details.
2. Enter the **Firm name on invoices**, **ABN**, **Heading** (it says "Invoice"
   unless you change it), **How to pay** and any **Text at the end**, such as a
   notice your bills must carry. Choose **Save**.

The address, phone and email come from your first active office, on Settings ›
Offices & teams. The software supplies no legal wording: have a lawyer check
yours.

## Set an hourly rate

1. Open Settings › Billing rates and choose **New rate**.
2. Choose the **Fee earner**, the date it applies **From**, and the **Hourly
   rate before GST**. Choose **Save**.

To change a rate, add a new one from a later date. Time already recorded keeps
its old rate. Without a rate, a person's chargeable time is refused.

## Set up costs on a matter

On the matter's **Costs** card:

- **Charging rule**: hourly or a fixed fee, from a date. An hourly rule sets the
  billing unit and can set one rate for the whole matter. With no rule, time is
  charged hourly at each person's rate, in 6-minute units. Rules are never
  edited; add a new one from a later date.
- **Estimate**: the amount before GST and how it was worked out. The Billing card
  then shows how much of it is used and warns when it is passed.
- **Disclosure**: records when, how and to whom costs were disclosed.
- **Agreement**: add a draft, then choose **Record signature** when it is signed.
  Signing one replaces the matter's earlier signed agreement.

## Record time

**With a timer:**

1. Open Billing › My time, choose the matter, type what you are doing, and
   choose **Start**.
2. When finished, choose **Stop and record**.

You can have one timer running at a time.

**By hand:**

1. On the matter, under **Billing**, choose **Record time**.
2. Enter the **Date**, **Minutes** and **What was done**. Untick **Chargeable**
   if it should not be billed.
3. Choose **Record**.

Minutes are rounded up to the billing unit. Time cannot be recorded for a future
date. You record your own time only, and your login must be
[linked to a staff record](firm-staff-and-access.md#add-a-staff-member).

## Correct or write off time

Choose the pencil beside the entry, on the matter's **Billing** card or in
Billing › My time. Only unbilled time has one. If it is on a draft invoice,
remove it from the draft first.

- **Correct**: change the date, minutes, description or whether it is
  chargeable. Changing anything but the description works out the amount again
  at the rate in force on that day.
- **Change amount**: charge less or more than was worked out, with a reason. The
  time stays as recorded. After this only the description can be corrected.
- **Write off**: the time stays on the matter, with your reason, and is never
  billed. **This cannot be undone.**

## Add a disbursement

1. On the matter, under **Billing**, choose **Add disbursement**.
2. Enter the date, the **Amount before GST**, a description and supplier.
3. Choose whether it has GST, and who it was **Paid by**: the firm, trust or the
   client.
4. Choose **Add**.

Only ones paid by the firm go on an invoice. The others are kept as a record,
so the client is not charged twice.

## Prepare and issue an invoice

1. On the matter, under **Billing**, choose **Draft invoice**. All unbilled time
   and disbursements are ticked. Untick what should wait for a later bill, and
   choose **Draft invoice**.
2. Check the lines. Remove one with the button beside it; it goes back to
   unbilled. **Add unbilled work** puts more on. Use **Add a line** for anything
   else, **including a fixed fee**, which is not added by itself.
   **Download PDF** shows how it will look, marked as a draft.
3. Choose **Issue**, set a due date or leave it empty for the firm's normal
   terms (30 days unless changed), and choose **Issue now**.

Issuing gives the invoice its number and **fixes it for good**. A draft can be
changed or removed with **Discard draft**; an issued invoice can only be
credited.

## Email an invoice, or print it

Open the issued invoice.

- **Email to client** opens a message with the invoice attached as a PDF. It is
  addressed to the main email on the client's contact page. Check the address
  and the wording, then choose **Send**. Replies come to your own email address.
- **Download PDF** saves it to print or send yourself.

**Emails** on the invoice lists each one: when, to whom, by whom, and the exact
PDF that went. "Not sent" means the mail server refused it. "Not confirmed" means
the server stopped before it could tell: ask the client before sending again.
"Sent" means the mail server accepted it, not that the client has read it. If an
address does not exist, the notice comes back to the server's own sending
address, not to you.

Emails need [outgoing mail](../setup.md#outgoing-mail) set up on the server.

## Credit an invoice

Open the invoice, choose **Credit**, enter the amount including GST and a
reason, and choose **Issue credit note**. You cannot credit more than is still
owing.

## Record a payment

1. Open Billing › Payments and choose **Record payment**.
2. Enter the date, amount, method, reference and who it is from.
3. Under **Settles invoice**, choose the invoice, or leave it for later.
4. Choose **Record**.

To put money against an invoice later, or split one payment over several, choose
**Allocate** beside the payment.

**Never record trust money here.** Costs paid from trust are recorded by the
[trust payment](trust.md#pay-our-costs-from-trust), which marks the invoice paid
itself.

## Reverse a payment

For a bounced cheque or a mistake, choose **Reverse** beside the payment and say
why. The invoices it paid are owing again, and the payment stays on record.

## See who owes money

Open Billing › Invoices and choose **Owing**. The
[dashboard](getting-started.md#the-dashboard) shows the total, and how much of it
is overdue.

## Not available yet

- Changing or writing off a disbursement from the screen.
- Recording time for someone else.
- Attaching receipts to disbursements.
- Statements of account, refunds and interest, and a credit note as a PDF.
