# Trust money

> ## Do not use this for real trust money yet
>
> This part is a working model. Before a firm records live trust money in it,
> it needs the Law Society's assessment for trust accounting software and a
> review by a trust accounting specialist. Until then, your existing trust
> system stays the official record. Use this only to learn and to test.

Trust money is held for someone else. This part keeps a separate ledger for each
person on each matter, so one person's money can never pay for another's.

**Permissions:** View trust ledgers, Receipt trust money, Withdraw trust money,
Reconcile trust accounts and Keep trust accounts. The starting staff role can
only look.

## Screens

| Screen | What it shows |
| --- | --- |
| Trust › Ledgers | Every ledger and its balance. Filter by account, status, holding money, or in debit |
| A ledger's page | Entries with a running balance, payments waiting to be authorised, authorities and statements |
| Trust › Cash book | Every receipt, payment and transfer in order, and payments waiting to be authorised |
| Trust › Reconciliations | Months still to reconcile and past reconciliations |
| Matter page › Money › Trust money card | The matter's ledgers and the total held |
| Settings › Trust accounts | The firm's trust accounts, the authorising setting and public holidays |

## Set up a trust account

1. Open Settings › Trust accounts and choose **Add account**.
2. Enter the **Account name**. It must include the words "law practice trust
   account" or "law practice trust a/c".
3. Enter the bank, opening date, BSB and account number, and choose **Save**.
   The last three cannot be changed later.
4. Under **Public holidays**, add each holiday for the year. **Do this every
   year.** A missing holiday makes due dates too early, and could let costs be
   taken before the client's time to object has ended.

## Open a ledger

1. On the matter, under **Trust money**, choose **Open a trust ledger**.
2. Choose the account, and who the money is **Held for**, with their address.
3. Choose **Open ledger**.

Open one ledger for each person whose money is held on the matter.

## Receipt trust money

1. Open the ledger and choose **Receipt**.
2. Enter the **Amount**, when it was received, its form, who it is **From** and
   the **Purpose**. A cheque also needs its **Drawer**.
3. Choose **Record receipt**. It gets the next receipt number.

Printable receipts are not available yet.

## Add a written authority

Money cannot leave a ledger without a written authority on it.

1. On the ledger, choose **Add authority**.
2. Choose the **Basis**, such as the client's written direction or legal costs
   on a bill given.
3. Enter who gave it and when, the most it allows (**Up to**), who it may be paid
   to, and what it says.
4. Choose **Add authority**.

Choose **Revoke** to cancel one.

## Make a payment

1. On the ledger, choose **Payment**.
2. Choose the **Authority**, then enter the amount, date, cheque or EFT, the
   reference, who it goes **To** and the **Purpose**.
3. Choose **Send to be authorised**. Nothing has moved yet.
4. A **second person** opens Trust › Cash book or the ledger, checks the payment
   under **Payments waiting to be authorised**, and chooses **Authorise** or
   **Reject**.

The payment is recorded only when it is authorised. The person who prepared it
can choose **Withdraw** to cancel it. A payment that would take the ledger below
zero is refused. The software records the payment; you still make it at the bank.

### Sole practitioners

If only one person in the firm may withdraw trust money, someone who can keep
trust accounts may turn on **One person may prepare and authorise the same
payment** under Settings › Trust accounts. The payment is still prepared first,
then authorised. Leave this off if two people can withdraw.

## Pay our costs from trust

1. [Issue the invoice](billing.md#prepare-and-issue-an-invoice) and give it to
   the client.
2. On the ledger, choose **Add authority** with the basis **Legal costs on a bill
   given**. Choose the **Bill** and enter the day it was given to the person.
3. Wait. Costs can be withdrawn once 7 business days have passed. Leave **Takes
   effect on** empty to have the date worked out.
4. **If the person objects, choose Revoke on the authority.** The software does
   not know about an objection unless you do this.
5. Then [make the payment](#make-a-payment), choosing the invoice in **Settles
   our invoice**.

When it is authorised, the invoice is marked paid as well. Do not also record it
under Billing › Payments.

## Transfer between ledgers

On the ledger the money leaves, choose **Transfer**, then the ledger it goes to,
the authority, amount, date and purpose. Both must be in the same trust account.
**A transfer happens at once; it does not wait for a second person.**

## Correct a mistake

Entries are never edited or deleted. On the ledger, choose **Reverse** beside the
entry and say why. An opposite entry is recorded and both stay visible. Then
record it again correctly.

Reversing a bounced cheque can leave a ledger in debit, and the screen warns you.
Put it right at once; what must be reported is for the practice to decide.

## Reconcile a month

Compares the bank, the cash book and the ledgers at the end of each month.

1. Open Trust › Reconciliations and choose the account. **Still to reconcile**
   lists each month and when it is due.
2. Choose **Reconcile** beside the month. The cash book and ledger totals are
   filled in.
3. From the bank statement, enter the balance, deposits not yet on it and
   payments not yet presented. Explain any other adjustment.
4. Choose **Save reconciliation**. It shows **Balanced** or **Does not balance**.
5. A **second person** checks it and chooses **Mark reviewed**.

Once a month is reconciled, nothing can be added with a date in or before it. So
check the figures first: a month can be reconciled only once.

## Give a statement

Print the ledger for the period from your browser and send it. Then choose
**Record statement** to record the period, why, and who it was sent to. The
software does not produce or send the statement itself.

## Close a ledger or account

Choose **Close ledger** once its balance is zero. An account can be closed under
Settings › Trust accounts when every ledger in it is at zero.

## Late records

Entries recorded more than 5 working days after their date are marked late in the
cash book. Reconciliations are due 15 working days after the month ends. Late
ones are accepted and marked, not blocked.

## Not available yet

- Controlled money, transit money and the statutory deposit.
- Printed receipts, cheques, statements, EFT files and monthly printouts.
- Importing bank statements or tracking unpresented cheques one by one.
- A second person for transfers and reversals.
- Reports to the Law Society and an external examiner's access.
