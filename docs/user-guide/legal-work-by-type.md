# Each kind of legal work

Every matter follows the same road: enquiry, conflict check, matter, work, bill,
close. That road is in [Legal work, step by step](legal-work-step-by-step.md).
**This page covers only what is different** for each kind of work, and which steps
matter most.

> The steps here are an example of how to use the software. They are not legal
> advice or a complete list. The lawyer decides what each matter needs.

| Kind of work | What the software has for it |
| --- | --- |
| [A dispute or court case](#a-dispute-or-court-case) | Court proceedings, orders, filing and service |
| [A will](#a-will) | Its own screens: wills and safe custody |
| [An estate](#an-estate) | Its own screens: probate, assets, debts, beneficiaries |
| [Buying or selling property](#buying-or-selling-property) | No special screens: workflow, custom fields, deadlines |
| [Family law](#family-law) | No special screens: restricted matters, linked matters, court |
| [A contract, lease or business sale](#a-contract-lease-or-business-sale) | No special screens: document versions, approval |
| [An employment claim](#an-employment-claim) | No special screens: deadlines, court proceedings |
| [Anything else](#anything-else) | Set it up yourself, in about five short steps |

Where there are no special screens, your own
[custom fields](setup.md#add-custom-fields), [stages](setup.md#add-stages),
[workflow](tasks-and-workflows.md#build-a-workflow) and
[templates](documents-and-templates.md#write-a-template) do the job. The stage names
below are suggestions: the owner adds them in Settings.

---

## A dispute or court case

For example, an unpaid invoice, faulty building work, or a claim against your
client.

**Stages you might set up:** Letter of demand, Pleadings, Evidence, Hearing.

1. **Enquiry.** Name every person and company on the other side as an *Other
   party*. Fill in **Urgent by** if a time limit is mentioned.
2. **As soon as the matter is open**, add the time limit as a *Limitation*
   [deadline](legal-work-step-by-step.md#step-13-record-the-deadlines) and have a
   second person verify it. Do this before anything else.
3. **Keep the evidence.** Upload contracts, photos and reports under **Documents**.
   Save the client's emails. If records must not be removed, place a
   [legal hold](matters.md#place-a-legal-hold).
4. **Letter of demand.** Generate it, have it approved, send it, and save the email.
   Add a task for the day you will follow it up.
5. **It settles.** Record the client's instruction to accept, upload the signed
   agreement, and add a deadline for each payment date in it. Then go to step 10.
6. **It does not settle.** Record the client's instruction to go ahead. Add the
   [proceeding](court-proceedings.md#add-a-proceeding), its parties, the documents
   filed and how they were served.
7. **Each court date** is a listing. Afterwards, record the outcome, or the
   adjournment.
8. **Each order**: add an obligation for each thing it requires, have it verified,
   and choose **Make deadline**.
9. **Barristers and experts** go under **Other people**. Their fees are
   disbursements.
10. **At the end**, record the outcome of the last listing, set the proceeding to
    Concluded, bill, and [close](legal-work-step-by-step.md#step-19-close-the-matter).

**If you act for the person being sued**, it is the same, but the first deadline is
the date to respond, taken from the document they were served with.

**Not built yet:** evidence lists, chronologies, offers of settlement and court
forms. Keep them as documents.

---

## A will

**Stages you might set up:** Instructions, Drafting, Signed.

```
Instructions ─> Prepare a will ─> Generate document ─> Approve ─> Sign ─> Safe custody
```

1. **Enquiry.** Add the person as the prospective client. For a couple, add both as
   prospective clients. Consider adding family members who may be affected as
   *Related party*, so that the check finds them.
2. **Meet the client.** Record it with **Write file note** under Emails, calls and
   notes: who was there, and what was said.
3. **Record the wishes.** On the matter's **Wills and estate** card, choose **Prepare
   a will**. Enter the executors, the gifts, and who shares what is left. A couple
   needs **two wills**.
4. **Generate the document** from your will template. Read it against the
   instructions. Send the draft to the client, and save the email.
5. **Changes?** Change the will's answers, save, and generate again. The Word file
   does not update itself.
6. **Approve.** Someone with the *Approve wills and estates* permission chooses
   **Approve**. The answers are then fixed, unless it is taken **Back to draft**.
7. **Signing.** After the client has signed, choose **Record signing**: when, where
   and who witnessed it. Upload the signed will to **Documents** and choose **Link
   the signed copy**.
8. **The original.** If the firm keeps it, choose **Take into safe custody** and say
   exactly where it is.
9. **An older will?** If you hold one, open it and choose **Retire**. This does not
   happen by itself.
10. **Bill and close.** The closing checks find an original you still hold. Keeping
    it is fine: write a note that it stays in safe custody.

**Years later** the client asks for the original: find it under Wills & estates ›
Safe custody and choose **Release**, even though the matter is closed. A change to
the will is new work, so it starts with a
[new enquiry](legal-work-step-by-step.md#someone-comes-back).

Powers of attorney have no screen of their own. Make them from a template, and use
the same **safe custody** for the originals.

More: [Wills and estates](wills-and-estates.md).

---

## An estate

Someone has died, and the firm helps the people looking after what they left.

**Stages you might set up:** Gathering assets, Application lodged, Administration,
Distribution.

```
Start an estate ─> Assets and debts ─> Application ─> Grant ─> Collect and pay
                                                                     │
                 Close <─ Print the account <─ Pay beneficiaries <─ Plan approved
```

### Start

1. **Enquiry.** The prospective client is usually the executor or the person
   applying, **not the person who died**. Add the person who died, and the
   beneficiaries you know of, as *Related party*.
2. **Open the matter**, check your client's identity, and record the engagement.
3. On the **Wills and estate** card, choose **Start an estate**. Enter who died,
   when, and whether there is a will. If the original will comes to the firm, take
   it into **safe custody**.

### Find out what there is

4. **Add an asset** for each thing owned, then **Value** it and say who gave the
   figure. Clear **Part of the estate** for anything that passes another way.
5. **Add a debt** for each bill or claim. An unpaid debt holds money back from the
   beneficiaries.
6. Write to banks and others from a template, and save their replies. Add tasks to
   chase the slow ones.

### Get the grant

7. On the **Probate** card, choose **New application**. When it is filed, choose
   **Lodged**.
8. If the court raises a question, choose **Court asked something**, and **Add a
   deadline** if there is a day to respond by. Then **Answer** it.
9. Choose **Record a grant** when it is made.

### Collect, pay and share out

10. As money comes in, choose **Sold or collected** beside the asset, or **Income**.
    As it goes out, choose **Pay** beside the debt, or **Expense**.
11. **Add a beneficiary** for each person: what they are entitled to, and where it
    says so. Someone with the approving permission compares it with the source and
    chooses **Check**.
12. Choose **New plan**. Say how much to hold back and what for, and how much each
    person gets. It must be **approved**. Then choose **Pay** beside each person as
    the money goes out, or **Hand over** to give someone the asset itself.
13. Choose **Print for beneficiaries**, read the PDF, and send it.
14. Bill the firm's own costs on the matter as usual. When the estate pays your
    bill, also enter it as an **Expense** of the estate.
15. When every debt is settled, every asset dealt with and **In hand** is zero,
    [close the matter](legal-work-step-by-step.md#step-19-close-the-matter). The
    closing checks look at all three.

![The estate account: what came in, went out and is left to share](images/estate-account.png)

> **Three kinds of money, kept apart.** The *estate account* covers all the
> estate's money, wherever it is. The *trust ledger* covers only what sits in the
> firm's trust account, so enter that money in both. *Billing* covers the firm's own
> fees.

**Is the family selling the house too?** Open a separate matter for the sale, and
choose **Link another matter** on the estate's page.

> Two points on this screen are [waiting for a lawyer's
> review](wills-and-estates.md#record-assets-and-debts): who may reject a debt, and
> handing over an asset while debts are unpaid. Ask the lawyer before doing either.

---

## Buying or selling property

There are no special screens for this yet, so a good workflow matters most.

**Set up once.** Custom fields such as *Property address*, *Settlement date*,
*Purchase price* and *Finance*. Stages such as Contract review, Exchanged,
Settlement booked, Settled. A workflow for a purchase and another for a sale.

1. **Enquiry.** The other side is the seller or the buyer. Add both owners if there
   are two. If a date is close, use **Urgent by**.
2. **Open the matter**, fill in the custom fields, and **start the workflow**.
3. Under **Other people**, add the other side, their solicitor, the agent and the
   lender. Put their reference beside each.
4. **Upload the contract** under Documents. Record your advice with a file note or
   the saved email, and the client's decision under **Client instructions**.
5. **After exchange**, add every date in the contract as a *Contractual*
   [deadline](legal-work-step-by-step.md#step-13-record-the-deadlines): finance,
   inspections, settlement. Give the clause as the source, and have each one
   verified.
6. **Searches and certificates** the firm pays for are **disbursements**. Upload the
   results.
7. **Any money you hold** for the client goes through a
   [trust ledger](legal-work-step-by-step.md#step-18-hold-and-use-trust-money),
   with its warning.
8. **Settlement day.** Mark the deadline met, change the stage, tell the client and
   save the email.
9. **Bill.** For a fixed fee, choose *Fixed fee* under **Charging rule**, and put
   it on the invoice with **Add a line**. Then close.

**If settlement moves**, use **Change date** on the deadline, and correct the custom
field as well. They are not connected.

**Not built yet:** settlement figures and adjustments, and any link to an
electronic settlement service. Work these out elsewhere and upload the result.

---

## Family law

What is different is privacy, and that one family often needs several matters.

1. **Enquiry.** Always enter **both** partners' full names, with any former names.
   The firm may have acted for the couple together before, on a house or a will.
   If it did, the check shows it, and the lawyer decides.
2. **Restrict the matter.** Tick **Restricted** as you open it, or choose **Restrict
   this matter** on the **Ethical wall** card. Then let in each person who needs it,
   **including whoever does the billing**. Nobody else sees it anywhere.
3. **Separate matters for separate issues**, such as the property settlement and the
   arrangements for the children. Under **Linked matters**, choose **Make it the
   parent** to join them. The same enquiry can open more than one: go back to it
   and choose **Open matter** again. Restrict each one: a wall on one does not cover
   the other.
4. **Financial documents** go under Documents. Add tasks to collect them from the
   client.
5. **An agreement**: keep each draft as a new version, and have the final one
   approved. Upload the signed copy.
6. **Court**: as for [a dispute](#a-dispute-or-court-case). One proceeding belongs
   to one matter on screen, so record it on the main one.
7. **Closing.** The checks do not count matters behind an ethical wall, so look at
   linked ones yourself.

**Not built yet:** parenting arrangements and asset pool screens.

---

## A contract, lease or business sale

Here the document is the work.

**Stages you might set up:** Drafting, Negotiation, Signed.

1. **Enquiry.** The other side is the landlord, buyer, supplier or partner. For a
   company, add its directors as *Related party*.
2. **Who gives instructions?** On the company's contact page, use **Who may
   instruct** to record the people allowed to.
3. **First draft.** Generate it from a template or upload it.
4. **Each round of changes** is a new version of the **same** document. Say what
   changed and who asked for it. The other side's mark-up is a version too.
5. **What the client accepts or refuses** goes under **Client instructions**.
6. **Final version.** A second person approves it. Send that exact version for
   signing.
7. **Signed copy.** Upload it. If you keep the original, take it into **safe
   custody**.
8. **Dates in the contract**, such as completion or an option to renew, are
   *Contractual* deadlines. A deadline years away is fine, but the closing checks
   will ask about it. Agree with the client who watches it before you close.
9. **Several matters for one business?** Put them in a [group](setup.md#add-groups)
   to find and count them together.

**Not built yet:** due diligence lists and conditions for completion. Use a workflow
with checklists.

---

## An employment claim

1. **Enquiry.** Ask for the date it happened, and put any time limit in **Urgent
   by**. Name the employer exactly, and any manager involved as a *Related party*.
2. **Decide quickly.** Time limits can be short. Run the check, decide and open the
   matter the same day if you can, then add the verified *Statutory* deadline.
3. **Collect** the contract, payslips and letters under Documents.
4. **Conciliation or a tribunal** is recorded as a
   [proceeding](court-proceedings.md), with the tribunal as the court. Add each
   conference as a listing: *Conference* and *Mediation* are among the kinds.
5. **Settlement.** Record the client's instruction, upload the signed agreement, and
   add a deadline for each payment.
6. **Bill and close.**

If you act for the employer, record who may instruct for the company, as in
[contracts](#a-contract-lease-or-business-sale).

---

## Anything else

Immigration, criminal, tax, advice work: anything can be run on the common road.
Before the first one, someone who can manage setup should:

1. Add the [matter type](setup.md#add-practice-areas-and-matter-types).
2. Add its [stages](setup.md#add-stages).
3. Add [custom fields](setup.md#add-custom-fields) for the few facts you always need.
4. Build a [workflow](tasks-and-workflows.md#build-a-workflow). Write down what you do
   today, step by step, and who does it.
5. Write the [templates](documents-and-templates.md#write-a-template) for the letters
   you always send.

Then follow [Legal work, step by step](legal-work-step-by-step.md).
**For simple advice** with no court or documents, most steps fall away: enquiry,
check, matter, engagement, file note, time, invoice, close.
