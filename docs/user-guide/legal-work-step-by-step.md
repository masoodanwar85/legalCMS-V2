# Legal work, step by step

How a piece of legal work goes through LegalCMS, from the first phone call to
the closed file: what happens, who does it, where you do it, and where it goes
next.

Read this page first if you are new. The other pages explain one screen at a
time; this one joins them up, and links to them for the finer points. Then see
[Each kind of legal work](legal-work-by-type.md) for what is different about a
court case, a will, an estate, a property purchase and others.

> This guide explains the software, not the law. It does not say which steps
> the law requires, or by when. The lawyer on the matter decides that.

**On this page**

- [The whole journey at a glance](#the-whole-journey-at-a-glance)
- [Before the first enquiry](#before-the-first-enquiry)
- Part 1, taking on the work: steps [1](#step-1-the-enquiry-comes-in) to [5](#step-5-open-the-matter)
- Part 2, setting up the file: steps [6](#step-6-check-who-the-client-is) to [10](#step-10-start-the-workflow)
- Part 3, doing the work: steps [11](#step-11-keep-a-record-of-what-is-said) to [14](#step-14-go-to-court)
- Part 4, the money: steps [15](#step-15-record-time-and-costs) to [18](#step-18-hold-and-use-trust-money)
- Part 5, finishing: steps [19](#step-19-close-the-matter) and [20](#step-20-after-closing), and [someone comes back](#someone-comes-back)
- [When things do not go to plan](#when-things-do-not-go-to-plan)
- [What to do every day, week and month](#what-to-do-every-day-week-and-month)
- [Where every part of the software fits](#where-every-part-of-the-software-fits)

## The whole journey at a glance

```
 1 Enquiry ─> 2 Conflict check ─> 3 Decision ─> 4 Accept ─> 5 Open the matter
                                      │                          │
                                      └─> Decline            6 Identity
                                                             7 People on the matter
                                                             8 Engagement
                                                             9 Costs
                                                            10 Workflow and tasks
                                                                 │
        ┌──────────────────┬──────────────────┬──────────────────┤
 11 Emails, calls    12 Documents       13 Deadlines        14 Court
        └──────────────────┴──────────────────┴──────────────────┤
                                                                 │
                       15 Time and costs ─> 16 Invoice ─> 17 Payment
                                   18 Trust money ───────────────┤
                                                                 │
                                          19 Close ─> 20 Closed files
```

Steps 1 to 5 happen in that order, and the software holds you to it. Steps 6 to
10 are usually done in the first days. Steps 11 to 18 go on side by side for as
long as the matter runs.

| Step | Where | Who usually does it | What it leads to |
| --- | --- | --- | --- |
| 1. Take the enquiry | Clients › Enquiries | Reception | A conflict check |
| 2. Check for conflicts | The enquiry's page | Reception or a lawyer | A decision |
| 3. Decide | The enquiry's page | A lawyer | Accept or decline |
| 4. Accept or decline | The enquiry's page | A lawyer | A matter, or the end |
| 5. Open the matter | **Open matter** on the enquiry | A lawyer | The matter's page, and a new client |
| 6. Check identity | The client's contact page | Reception or a lawyer | A dated record of the check |
| 7. Add the people | Matter › Team, Other people | The responsible lawyer | Tasks reach the right person |
| 8. Record the engagement | Matter › Engagement | The responsible lawyer | Clear scope, accepted by the client |
| 9. Set the costs | Matter › Costs | The responsible lawyer | How time is charged |
| 10. Start the workflow | Matter › Tasks | The responsible lawyer or paralegal | A dated list of tasks |
| 11. Record what is said | Matter › Emails, calls and notes | Everyone | A full history |
| 12. Prepare documents | Matter › Documents | Lawyer or paralegal | An approved version |
| 13. Record deadlines | Matter › Deadlines | One person enters, **another checks** | Calendar, reminders |
| 14. Run the court case | Matter › Court proceedings | Lawyer or paralegal | Listings and more deadlines |
| 15. Record time and costs | Matter › Billing | Everyone who works on it | Unbilled work |
| 16. Send the invoice | Matter › Billing | Accounts, or the lawyer | An amount owing |
| 17. Record the payment | Billing › Payments | Accounts | A settled invoice |
| 18. Hold trust money | Matter › Trust money | Accounts, **with a second person** | A ledger for that client |
| 19. Close the matter | Matter › Closing | Someone allowed to close | A closed file |
| 20. Keep the file | Matters › Closed files | The owner | The end of the keeping period |

"Who usually does it" is a suggestion. What each person *can* do depends on
their [role](firm-staff-and-access.md#create-or-change-a-role). If a button named
here is missing, your role does not have it.

### The example used on this page

Lines marked **Example** follow one made-up matter. Ellen Marchbanksia paid
Kestrel Example Fitouts a deposit for a kitchen that was never fitted, and wants
her money back. The steps were tried on the real screens with this example.

## Before the first enquiry

The owner sets these up once. The full list is in
[Set up a new firm](getting-started.md#set-up-a-new-firm).

| Set this up | Because later |
| --- | --- |
| [Users, roles](firm-staff-and-access.md#give-someone-a-login) and [staff](firm-staff-and-access.md#add-a-staff-member), linked together | Only linked staff can record time and have tasks |
| **At least two people** who can approve | You cannot check your own deadline, document or trust payment |
| [Matter types](setup.md#add-practice-areas-and-matter-types), [stages and custom fields](setup.md#add-stages) | They describe each matter, and decide which workflows it is offered |
| [Workflows](tasks-and-workflows.md#build-a-workflow) | One choice then creates all the usual tasks |
| [Document templates](documents-and-templates.md#write-a-template) | Letters fill themselves in from the matter |
| [Billing rates](billing.md#set-an-hourly-rate) | Without a rate, chargeable time is refused |
| [Invoice details](billing.md#set-what-your-invoices-say) | Your name, ABN and how to pay appear on every bill |
| [Existing clients and matters](importing-your-data.md) | A conflict check only finds people who are in LegalCMS |

---

## Part 1: Taking on the work

### Step 1: The enquiry comes in

Someone rings, writes, walks in or is referred. They are **not a client yet**, so
nothing goes under Contacts or Clients. It goes under Enquiries.

1. Open Clients › Enquiries and choose **New enquiry**.
2. Set when it was **Received** and its **Source**.
3. In **Summary**, write in a sentence or two what they want.
4. If they mention a date, fill in **Urgent by** and **Why urgent**.
5. Under **Parties**, enter the person asking as *Prospective client*. Choose
   **Add party** for the *Other party*, and for any *Related party* such as a
   spouse or a director.
6. Choose **Take enquiry**.

Ask for the other side's full name every time. Without it the conflict check has
nothing to look for.

If you meet or speak with them before deciding, note it under **Consultations** on
the same page.

> **Example.** Hannah at reception takes the call. She enters Ellen as the
> prospective client, with her phone and email, and Kestrel Example Fitouts, an
> organisation, as the other party. Ellen thinks a time limit may apply, so Hannah
> fills in **Urgent by**.

**Urgent by is only a note.** Nobody is reminded of it. Tell the lawyer, and
record the real date as a [deadline](#step-13-record-the-deadlines) as soon as the
matter is open.

**Where it goes next:** it waits in the list as **Open**. The line at the top of
its page always says what it is waiting for: here, a conflict check.

### Step 2: Check for conflicts of interest

The firm must know whether it already acts for the other side, or knows
something that matters.

1. On the enquiry, choose **Run conflict check**.
2. Read each possible match and why it matched. Choose a name to open it.

![A conflict check that found the other side is already a client](images/conflict-check.png)

The search is generous on purpose. Expect matches that mean nothing, such as two
people who share a phone number. No match does not prove there is no conflict: it
only means your records show none.

> **Example.** Three matches. Ellen's phone number is the same as another
> client's, that client's wife appears because they are related, and Kestrel is
> already on file.

**Where it goes next:** to a lawyer. The software never decides.

### Step 3: The lawyer decides

Under **Decision**, choose the **Outcome**, give your **Reasons**, and choose
**Record decision**.

| Outcome | When | What happens next |
| --- | --- | --- |
| **No conflict** | The matches mean nothing | The enquiry can be accepted |
| **Act with consent** | There is an issue, but those affected agree | Record who consented, when and how, with **Record consent**. Then it can be accepted |
| **Cannot act** | The firm must not take it | Decline it |

A decision is needed even when nothing was found.

> **Example.** Daniel opens Kestrel and sees it is the other side in a different
> matter, never a client. He rings Ellen about the phone number: a typing mistake.
> He chooses No conflict and writes why.

If Daniel corrected the phone number on the enquiry, the check would no longer
count. **Any change to the parties means running the check again.**

### Step 4: Accept or decline

In the **Next** box:

- **Accept**: the firm will take the work. The button stays grey until the check is
  cleared.
- **Decline**: type the reason first. The enquiry is kept, because a later
  conflict check needs to find it.
- **Withdrawn**: they went elsewhere or changed their mind.

**Where it goes next:** an accepted enquiry shows **Open matter** and **Convert to
clients**. Choose **Open matter** when there is work to start, which is nearly
always. **Convert to clients** only makes them a client for now; you can open the
matter later.

### Step 5: Open the matter

A **matter** is one piece of work. From here on, everything happens on its page.

1. On the accepted enquiry, choose **Open matter**.
2. Give it a clear **Title**, such as "Smith v Jones: unpaid invoice".
3. Choose the **Matter type**. It decides which stages, custom fields and
   workflows you are offered.
4. Choose who is **Responsible**. Do not leave this empty: if nobody else is
   assigned to a deadline, this is the person who is told.
5. If only named people should see it, tick **Restricted**. This box shows only if
   you may manage ethical walls.
6. Choose **Open matter**.

This is the moment several things happen by themselves:

- The matter gets its number, such as M00016.
- The prospective client becomes a **contact** and a **client**, with a client
  number. The other party does not. Were they a client already? Say so **before**
  you open the matter: see [Someone comes back](#someone-comes-back).
- The **Timeline** starts, with a line saying which enquiry it came from.

![A matter's page, open on its overview](images/matter-page.png)

The page opens on an overview. Everything else is under the tabs: the steps below
name the tab, then the card on it.

There is no "New matter" button anywhere else. That way no matter can begin
without a conflict check. The one exception is matters
[imported](importing-your-data.md) when your firm first starts.

---

## Part 2: Setting up the file

Do these in the first days, in any order. All but the first are on the matter's
page.

### Step 6: Check who the client is

1. On the matter, under **People & details**, choose the client's name to open
   their contact page. Choose **Edit** to add their address and anything missing.
2. On the **Identity** card, choose **Record identity check**.
3. Say how it was done, the outcome, the **Standard followed**, and which document
   was seen. Only the last four characters of its number are kept.
4. Set **Review by** if you want to be reminded to check again.
5. If the client is a company, use **Who may instruct** to record the people
   allowed to speak for it.

More: [Record an identity check](contacts-and-clients.md#record-an-identity-check).

### Step 7: Add the people

- **Team**: who in the firm works on it, and as what: supervisor, lawyer,
  paralegal or assistant. **Do this before step 10.** A workflow gives its tasks to
  whoever holds each role.
- **Other people**: the other side, their solicitor, barristers, experts,
  witnesses, executors, agents. They must be a
  [contact](contacts-and-clients.md#add-a-contact) first.
- **Clients**: add a second client if you act for more than one, such as a couple.
- **Linked matters**: join it to related work for the same client.

> **Example.** Daniel is responsible. He adds Priya as supervisor, Sofia as
> paralegal, and Kestrel under Other people as the other party.

Does someone in the firm need to be kept out, for example because they used to
work for the other side? Put up an
[ethical wall](matters.md#put-up-an-ethical-wall) now, before anything is written
down.

### Step 8: Record what you were engaged to do

1. Under **People & details**, on the **Engagement** card, choose **New
   engagement**. Write what the firm will do and, just as important, what is
   **not** included. Choose **Save draft**.
2. Prepare the letter itself under [Documents](#step-12-prepare-documents) and send
   it from your own email.
3. When the client agrees, choose **Record acceptance**, then **Attach signed
   letter**.

If you act for two clients, each must accept. If the work grows later, choose
**Replace** and have the new scope accepted.

> **Example.** "Write a letter of demand and, if it is not paid, run a claim to
> its first hearing." Not included: any appeal.

When the client tells you what they want done, now or at any later point, record
it under **Emails & notes**, on the **Client instructions** card. Instructions
are not edited: a change of mind is a new entry that replaces the old one, and
both stay.

### Step 9: Set the costs

Under **Money**, on the **Costs** card:

| Choose | To record |
| --- | --- |
| **Charging rule** | Hourly or a fixed fee, and from when. With no rule, time is charged hourly at each person's rate |
| **Estimate** | What you expect it to cost. The Billing card then shows how much of it is used |
| **Disclosure** | When, how and to whom you explained the costs |
| **Agreement** | The costs agreement. Choose **Record signature** once it is signed |

> The software records these. It does not tell you when costs must be disclosed
> or whether what you said was enough.

> **Example.** Hourly, with an estimate of $4,500 before GST, given to Ellen by
> letter. Her signed agreement is recorded the same day.

Is the client paying money up front to be held for them? See
[step 18](#step-18-hold-and-use-trust-money).

### Step 10: Start the workflow

A workflow is your firm's own standard list of steps for this kind of matter.

1. Under **Tasks & dates**, on the **Tasks** card, choose **Start a workflow**.
   Pick one and choose **Start**.
2. All its tasks appear at once with dates and people.
3. Look for tasks with **no name beside them**. Nobody on the team has that role,
   so open each one and assign someone.
4. Use **Add task** for anything extra.

> **Example.** The workflow makes "Collect the documents" for Sofia, the
> paralegal, and "Write a chronology" for a lawyer. Daniel is *Responsible*, not
> *Lawyer*, so the second task has nobody. He opens it and assigns himself.

Each person now sees their own tasks on their dashboard and under Matters ›
Tasks. No workflow for this kind of work? Add tasks by hand, or
[build one](tasks-and-workflows.md#build-a-workflow) so next time is quicker.

As the work moves on, change the **Stage**: under **People & details**, choose
**Edit** on the **Details** card. It is how
others see at a glance where the matter is up to, and
[Matters by status](reports.md#count-matters-by-status) counts by it.

---

## Part 3: Doing the work

These go on side by side for the life of the matter.

### Step 11: Keep a record of what is said

Under **Emails & notes**, use the **Emails, calls and notes** card.

| What happened | Choose |
| --- | --- |
| An email you sent or received | **Save email**. First save it from your mail program as a file |
| A phone call | **Record call** |
| A meeting, or advice you gave | **Write file note** |

LegalCMS does not send or collect your email. Get into the habit of saving
important ones the same day.

Entries are never edited. **Correct** adds a new version beside the old one, and
**Withdraw** takes an entry off if it is on the wrong matter.

Three cards look alike. Use the right one:

- **Client instructions**: what the client told you *to do*.
- **Emails, calls and notes**: what was *said*, by anyone.
- **Timeline**: a short note about progress. It also fills in by itself.

> **Example.** Ellen rings with the date she paid. Daniel records the call. The
> call is not billed by itself: he records his time in
> [step 15](#step-15-record-time-and-costs).

### Step 12: Prepare documents

Use the **Documents** tab. A document goes through these stages:

```
Generate or upload ─> Version 1 ─> edit in Word ─> Upload new version ─> Approve ─> Send
```

1. Choose **Generate from template**, pick the template and fill in what it asks.
   You get a Word file and a PDF. Or choose **Upload** for a file you already have.
2. Open the document and **read it**. To change it, download the Word file, edit
   it, and choose **Upload new version**.
3. Someone **other than the person who made that version** opens it and chooses
   **Approve**.
4. Send the approved version from your own email, then
   [save that email](#step-11-keep-a-record-of-what-is-said) on the matter.

Approval covers that exact version. A newer one needs approving again.

> **Example.** Daniel generates the letter of demand from the firm's "Letter to
> client" template and edits it. Priya approves version 2, and Daniel emails it.

More: [Documents and templates](documents-and-templates.md).

### Step 13: Record the deadlines

A **deadline** is a legal date: a time limit, a court date for filing, a date in a
contract. A **task date** is only your firm's own plan. Never keep a legal date
only as a task.

1. Under **Tasks & dates**, on the **Deadlines** card, choose **Add deadline**.
2. Enter what is due, the kind, and the date **exactly as the source states it**.
3. Give the source and a reference that someone else can look up.
4. Choose who is **Responsible**, and **Add deadline**. It shows **Not verified**.
5. **A second person** opens it, compares it with the source and chooses
   **Verify**.
6. Set **Remind days before** on its page. Without it, no email is sent.

The software never works out a legal date for you.

**Where it goes next:** the calendar, the responsible person's dashboard, and
their email when the reminder comes due. When it is done, choose **Mark met**. If
the date moves, choose **Change date**. It must then be verified again.

> **Example.** The lawyer has worked out the last day to file Ellen's claim.
> Daniel enters it as a *Limitation* deadline and Priya verifies it. The **Urgent
> by** note from the enquiry has now done its job.

### Step 14: Go to court

Only if the work goes to a court or tribunal. If not, skip to
[step 15](#step-15-record-time-and-costs).

1. Under **Court**, choose **Add proceeding**. Enter the title,
   court and file number. The case now has its own page.
2. Under **Parties & details**, add each party, ticking **Our client**.
3. Under **Filing & service**, choose **Add filed document** for what was lodged,
   and **Record service** for what was given to the other side, how and when.
4. Under **Listings & deadlines**, add each court date. It appears in the calendar.
5. Choose **Who is going** from the firm. Until you do, the hearing is counted
   under **Nobody assigned** on the dashboard.
6. After each date, choose **Heard** and type the **Outcome**, or choose
   **Adjourn** and give the new date.

**When the court makes an order**, turn it into deadlines:

```
Add order ─> Add obligation ─> a second person: Verify ─> Make deadline
```

Add one obligation for each thing the order requires, by anyone. **Make deadline**
puts it on the matter with your other deadlines, already verified.

![An order, with the deadline made from it](images/court-order.png)

> **An adjournment never moves a deadline.** Check each one yourself.

> **Example.** Kestrel does not pay, so the claim is filed and served. The first
> listing is adjourned two weeks. The court orders evidence by 1 February: Daniel
> adds the obligation, Priya verifies it, and it becomes a deadline.

When the case ends, set the proceeding's **Status** to Concluded or Discontinued.
More: [Court proceedings](court-proceedings.md).

---

## Part 4: The money

### Step 15: Record time and costs

Record time on the day you do the work.

- **As you work:** Billing › My time, choose the matter, then **Start**, and **Stop
  and record** at the end.
- **Afterwards:** at the top of the matter's page, choose **Record time**.
- **Money the firm paid out**, such as a filing fee: choose **Add disbursement**.

Time is rounded up to the billing unit and charged at your rate for that day. You
can only record your own.

> **Example.** Daniel records 50 minutes. In 6-minute units that is 54 minutes,
> which at $430 an hour is $387. Sofia adds a $120 company search. The Billing card
> shows $507 unbilled, and 11% of the estimate used.

### Step 16: Send the invoice

1. Under **Money**, on the **Billing** card, choose **Draft invoice**. Untick
   anything that should wait, and choose **Draft invoice** again.
2. Check the lines. For a **fixed fee**, use **Add a line**: it is not added for
   you. **Download PDF** shows how it will look.
3. Someone with the *Issue invoices* permission chooses **Issue**, then **Issue
   now**. It gets its number and **can no longer be changed**.
4. Choose **Email to client**, check the address and wording, and choose **Send**.
   Or download the PDF and send it yourself.

A mistake after issuing is put right with **Credit**, not by editing.

> **Example.** Graham in accounts issues INV000011: $507 plus GST, $557.70 in all,
> due in 30 days.

### Step 17: Record the payment

When the money reaches the firm's **office** account:

1. Open Billing › Payments and choose **Record payment**.
2. Enter the amount and who it is from, and choose the invoice under **Settles
   invoice**.
3. Choose **Record**.

The invoice stops showing as owing. If a payment later bounces, choose
**Reverse**.

Not paid? Reports › [Unpaid bills](reports.md#see-which-bills-are-overdue) shows
who owes what and for how long. The software does not chase clients: add a task to
ring them.

### Step 18: Hold and use trust money

> **Not for real trust money yet.** Read the [warning](trust.md) first. Until your
> firm has the assessment and review it describes, your existing trust system
> stays the official record.

Trust money belongs to the client, or to someone else, until it is paid out. Never
record it under Billing › Payments.

**Money comes in**

1. Under **Money**, on the **Trust money** card, choose **Open a trust ledger**
   and say who the money is held for.
2. On the ledger, choose **Receipt**.

**Money goes out.** Every payment needs a written authority and two people:

```
Add authority ─> Payment ─> Send to be authorised ─> a second person: Authorise
```

**To pay your own invoice from it**, issue the invoice first, then add an authority
with the basis **Legal costs on a bill given** and wait until the date shown under
**Usable from**. When you make the payment, choose the invoice in **Settles our
invoice**. The invoice is then marked paid as well, so do step 17 **or** this,
never both. If the client objects to the bill, **Revoke** the authority.

More: [Pay our costs from trust](trust.md#pay-our-costs-from-trust).

---

## Part 5: Finishing

### Step 19: Close the matter

First finish what you can. Closing with unfinished tasks is allowed if you give a
reason, but they then stay on the closed matter as unfinished.

1. Mark tasks done, or cancel the workflow if the rest is not needed.
2. Mark deadlines met, or vacate them. Set court proceedings to Concluded or
   Discontinued.
3. Bill what is left, and collect it.
4. Pay out any trust money and close the ledger.
5. Give back original documents, and record that with **Release** if they were in
   safe custody.

Then, under **People & details**, on the **Closing** card:

6. Choose **Start closing**, type how the matter ended, and choose **Run the
   checks**.

   ![The closing checks, some clear and some still open](images/closing-checks.png)

7. Go back and finish anything marked **Open**, then choose **Check again**. If
   something may stay open, type why. You must always say what happened to
   original documents.
8. Choose **Save notes**.
9. Someone with the *Close matters* permission chooses **Close matter**.

> **Example.** Kestrel pays and Ellen's invoice is settled. The checks still find
> the court case, two deadlines and three tasks. Daniel finishes those, notes that
> there were no original documents, and Priya closes the matter.

### Step 20: After closing

- The matter stays on file, and searches and conflict checks still find its
  people. Nothing is deleted.
- **Matters › Closed files** shows how long each file is kept, using the periods
  the owner [entered](setup.md#set-how-long-files-are-kept).
- If the firm no longer acts for the person at all, open their contact page and
  choose **Mark former client**.
- A former client rings? You can still record the call on the closed matter.
- **New work for the same client is a new enquiry.** See
  [Someone comes back](#someone-comes-back).
- The same work starts again? Choose **Reopen matter** and say why.

### Someone comes back

An existing or former client with new work starts again at
[step 1](#step-1-the-enquiry-comes-in), because the other side may be someone you
now act for. Then tell LegalCMS it is the same client, so the new matter goes
under their existing number:

1. Run the conflict check as usual. It finds them in your records.
2. Beside the match, choose **Same person** (or **Same organisation**). Open the
   name first if you are not sure: two people can share a name.
3. It now says **Will use this record**. Chose the wrong one? Choose **Not
   them**.

![A returning client linked to their existing record](images/returning-client.png)

You can do this before or after the lawyer decides, up to the moment the matter is
opened. The decision still counts. If you forget, the **Next** box and the **Open a
matter** page both remind you when somebody looks like a person in your records.

Your existing record is kept as it is. If they gave a new phone number or address,
update their contact page yourself.

**If a second record was made anyway**, [merge the two](contacts-and-clients.md#merge-a-duplicate)
the same day, before any bill or trust money. After that it may be refused.

---

## When things do not go to plan

| What happened | What to do |
| --- | --- |
| A time limit is close and the matter is not open yet | Run the check and decide the same day, open the matter, then add the deadline at once |
| The other side turns out to be a client | Record **Cannot act** and **Decline**, or **Act with consent** if the lawyer decides that is proper |
| A new party appears after the matter is open | Conflict checks run on enquiries. Search Clients › Contacts for them, and ask the lawyer. Then add them under **Other people** |
| The client changes their mind | Record a new instruction with **Replace**. If the work itself changes, also **Replace** the engagement |
| The work will cost more than estimated | Add a new **Estimate**, and record how you told the client with **Disclosure** |
| Work stops for a while | Set **Status** to On hold. Deadlines keep running |
| Someone leaves the firm | Reassign their tasks, deadlines and hearings, change the responsible person, then [stop their sign-in](firm-staff-and-access.md#stop-someone-signing-in) |
| An email, call or note was saved on the wrong matter | **Withdraw** the entry, and save it on the right one |
| An issued invoice is wrong | **Credit** it, then bill correctly |
| Records may be needed for a claim or complaint | [Place a legal hold](matters.md#place-a-legal-hold) |
| A client came back with new work | [Use the record you already have](#someone-comes-back) |
| The same person is in Contacts twice | [Merge them](contacts-and-clients.md#merge-a-duplicate) |
| You need to know who changed something | [Change log](firm-staff-and-access.md#see-who-changed-what) |
| "Someone else changed this since you opened it" | Reload the page and make your change again |

## What to do every day, week and month

| When | Who | Do this |
| --- | --- | --- |
| Every day | Everyone | Read the [dashboard](getting-started.md#the-dashboard). Do today's tasks. Save emails, and record calls and time |
| | Reception | Enter new enquiries. Check none is still waiting for a check |
| | Lawyers | Decide waiting conflict checks. Look at **Nobody assigned** on the dashboard |
| | Second approver | Calendar › Deadlines, tick **Not yet verified**. Matters › Tasks, filter by **Awaiting approval** |
| | Accounts | Record payments. Authorise trust payments that are waiting |
| Every week | Lawyers | Calendar › Deadlines, **Due within a month**. Update the stage of each matter |
| | Supervisor | Matters › Tasks, **Everyone**, **Overdue** |
| Every month | Accounts | Bill unbilled work. Reports › Unpaid bills. [Reconcile](trust.md#reconcile-a-month) each trust account |
| | Owner | Reports › Time per person and Matters by status |
| Every year | Owner | Enter public holidays for trust. Review [rates](billing.md#set-an-hourly-rate). Renew practising certificates and add the new ones. Look through Matters › Closed files |

![The dashboard, where each day starts](images/dashboard.png)

## Where every part of the software fits

| Part | Used in |
| --- | --- |
| [Enquiries and conflict checks](enquiries-and-conflicts.md) | Steps 1 to 4 |
| [Contacts and clients](contacts-and-clients.md) | Made in step 5; identity in step 6; people in step 7 |
| [Matters](matters.md) | Steps 5 to 20: everything hangs off the matter |
| [Tasks and workflows](tasks-and-workflows.md) | Step 10, then every day |
| [Emails, calls and file notes](communications.md) | Step 11 |
| [Documents and templates](documents-and-templates.md) | Step 12, and the letter in step 8 |
| [Calendar and deadlines](calendar-and-deadlines.md) | Step 13 |
| [Court proceedings](court-proceedings.md) | Step 14 |
| [Billing](billing.md) | Costs in step 9; steps 15 to 17 |
| [Trust money](trust.md) | Step 18; month end |
| [Wills and estates](wills-and-estates.md) | [Wills](legal-work-by-type.md#a-will) and [estates](legal-work-by-type.md#an-estate) |
| [Reports](reports.md) | Step 17; every month |
| [Firm, staff and access](firm-staff-and-access.md) | Before you start; when people join or leave |
| [Setup](setup.md) | Before you start |
| [Importing your data](importing-your-data.md) | Once, when your firm moves to LegalCMS |
| [Dashboard and reminder emails](getting-started.md#the-dashboard) | Every day |
| [AI providers](ai-providers.md) | Nothing uses AI yet. No step needs it |
