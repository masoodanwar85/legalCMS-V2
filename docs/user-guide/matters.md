# Matters

A matter is one piece of work for one or more clients. Its page is where most
of the day's work happens.

**Permissions:** View matters and Manage matters. Closing and reopening need
**Close matters**, which only the owner role has at first. Ethical walls need
**Manage ethical walls**. Each card on the page also needs its own area's permission,
such as View billing.

## Screens

| Screen | What it shows |
| --- | --- |
| Matters › Matters | Matters you are allowed to see. Search by number, title or client; filter by status. A lock marks a restricted matter |
| Open a matter | The short form that turns an accepted enquiry into a matter |
| A matter's page | An overview, and a tab for each kind of work |
| Matters › Closed files | Closed matters, and those on a legal hold, by how long they are kept |

A matter's page opens on **Overview**: what is due next, what was last said,
where the money stands and who is involved. The rest is under tabs, and you see
only those your role allows:

| Tab | Card | What it holds | Guide |
| --- | --- | --- | --- |
| Tasks & dates | Tasks | Workflows and tasks | [Tasks and workflows](tasks-and-workflows.md) |
| | Deadlines | Legal deadlines | [Calendar and deadlines](calendar-and-deadlines.md) |
| Court | Court proceedings | Court cases | [Court proceedings](court-proceedings.md) |
| Emails & notes | Emails, calls and notes | What was said: emails, phone calls and file notes | [Emails, calls and file notes](communications.md) |
| | Client instructions | What the clients told the firm to do | This page |
| Documents | Documents | Files and generated documents | [Documents and templates](documents-and-templates.md) |
| Money | Billing | Time, disbursements and invoices | [Billing](billing.md) |
| | Costs | How it is charged, estimates, disclosures, agreements | [Billing](billing.md#set-up-costs-on-a-matter) |
| | Trust money | Trust ledgers and what they hold | [Trust money](trust.md) |
| People & details | Details | Title, status, type, stage, group, custom fields | This page |
| | Engagement | What the firm agreed to do, and who accepted it | This page |
| | Wills and estate | Wills, originals in safe custody, and the estate | [Wills and estates](wills-and-estates.md) |
| | Closing | The checks before closing, and every earlier closing | This page |
| | Keeping this file | How long the file is kept, and its legal holds | This page |
| | People, Linked matters | Who and what is connected | This page |
| | Ethical wall | Who may not, or who alone may, see it | This page |
| History | Timeline | What happened and when, and your notes | This page |

**Record time** and **Add**, at the top of every tab, go straight to the form for
time, a task, a deadline, a phone call, a file note, a document or a timeline
note.

## Open a matter

A matter can only be opened from an enquiry whose conflict check is cleared and
which has been accepted. There is no "new matter" button, on purpose.

Matters your firm already had when it started with LegalCMS can be
[imported](importing-your-data.md) instead. They show **Imported, no conflict check
recorded here**.

1. Open the [accepted enquiry](enquiries-and-conflicts.md) and choose **Open
   matter**.
2. Check the **Title**, and choose the **Matter type** and the **Responsible**
   person.
3. Tick **Restricted** if only named people should see it.
4. Fill in any custom fields. Those marked * are required.
5. Choose **Open matter**.

It gets the next matter number, and the prospective clients become its clients.

## Change a matter's details, stage or status

Under **People & details**, choose **Edit** on the **Details** card. Change the
fields and choose **Save**.

- **Status**: Open or On hold. To close it, see
  [Close a matter](#close-a-matter).
- **Stage**: where the work is up to. The choices come from
  [Setup](setup.md#add-stages). Changing the matter type clears a stage that
  does not belong to the new type.

## Record the engagement

> The software records what was agreed. It does not tell you whether an
> engagement is needed, or whether its wording is good enough.

1. Under **People & details**, on the **Engagement** card, choose **New
   engagement**.
2. Type what the firm will do, and what is not included. If the same clients
   have linked matters, you can choose those it also covers.
3. Choose **Save draft**. You can still **Edit** it.
4. When a client accepts, choose **Record acceptance**. Choose the client, the
   date and how, and say where the signed copy or message is. If someone else
   accepted for them, record who and on what authority.
5. Beside the acceptance, choose **Attach signed letter**. Pick a document of
   this matter or upload the signed copy, then choose **Attach**. Uploaded copies
   also appear under Documents.

The letter stays at the version you attached, even if the document gets a newer
one. The cross takes it off the acceptance but keeps the document.

Each client accepts separately. It shows as Accepted once all of them have.
After the first acceptance the text cannot change.

**If the work changes**, choose **Replace** and write the new engagement. The
old one stays in force until every client has accepted the new one, and is kept.
The new one must cover every open matter the old one did.
**End** finishes an engagement that no longer applies.

## Record an instruction

Under **Emails & notes**, on the **Client instructions** card, choose **Record
instruction**. Choose the
client, when and how they told you, and type what they said.

Instructions cannot be edited. If the client changes their mind, choose
**Replace** beside the old one. Both stay on the record.

## Close a matter

1. Under **People & details**, on the **Closing** card, choose **Start
   closing**, type how the matter ended, and choose **Run the checks**. It looks
   for open sub-matters, tasks, deadlines and proceedings, unbilled work, unpaid
   invoices, trust money, unsigned wills, originals in safe custody and an
   unfinished estate. It does not count matters behind an ethical wall, so check
   those yourself.
2. Finish what is still open, then choose **Check again**. If something may stay
   open, type a note saying why. You must always say what happened to original
   documents, because not every one need be in the safe custody register, and on a fixed-fee
   matter whether the fee has been billed.
3. Choose **Save notes**.
4. Someone with the **Close matters** permission chooses **Close matter**.

The checks run once more at that moment. If something has changed, the matter
stays open and that point needs a new note. **Stop closing** abandons it.

A closed matter takes no new tasks, deadlines, court proceedings, time,
disbursements, engagements or instructions, and its finished tasks and deadlines
cannot be reopened. Reopen the matter first.

A matter is never deleted. The **Keeping this file** card says how long the
closed file is kept.

## See how long a file is kept

> The software works out dates from the periods your firm enters. It does not
> know what the law or your insurer requires.

The owner sets the periods in [Setup](setup.md#set-how-long-files-are-kept).
Each runs from the day the matter closed. Reopening a matter stops it, and the
next closing starts it again.

Matters › Closed files first shows files whose period has ended. Use the list at
the top to see the others, such as those with no period set. Nothing is removed
automatically, and there is no way yet to dispose of a file.

## Place a legal hold

Use a legal hold when records must be kept, for example because a claim is
expected. It is not the same as the status **On hold**.

1. On the **Keeping this file** card, choose **Place a legal hold**.
2. Say why, and choose **Place hold**.

While it lasts, nobody can remove the matter's court orders, obligations,
filings, service records, parties, calendar events or estate records, release an
original from safe custody, or take a signed letter off its
engagement, or withdraw an email, call or file note. Everyday work carries on, including changes to draft invoices and to
the people on the matter.

Someone with the **Release legal holds** permission ends it with **Release**, and
must say why. If there are several holds, the matter is held until the last is
released. Released holds stay listed.

## Reopen a matter

On the **Closed** card, choose **Reopen matter** and say why. Each earlier
closing stays listed there, with its checks and notes.

## Add people

Under **People & details**, on the **People** card, choose **Add person**. Say
whether they are a client, a team member or another person, fill in the rest and
choose **Add**.

- **Client:** search for the client. A matter always keeps at least one client.
  The first is the primary client; if removed, the next takes over.
- **Team member:** choose a staff member and role. There is one responsible
  person: giving that role to someone else moves the previous one to Lawyer.
  Roles matter, because
  [workflows assign tasks by role](tasks-and-workflows.md#build-a-workflow).
- **Other person:** search for a contact and choose their role (other party,
  barrister, witness, executor and so on).

To change someone's role in the team or take a person off, choose **Edit** on the
same card. Choose **Done** when finished.

## Write a note on the timeline

Under **History**, choose **Add a note**. Type it, add more detail if needed, and
choose **Add note**. The timeline also records changes by itself. Entries
cannot be edited or deleted, so add a correcting note instead.

## Link matters

Under **People & details**, on the **Linked matters** card, choose **Link a
matter**. Search for the other matter, then choose **Link as related**, or
**Make it the parent** if this one is part of the other.

## Put up an ethical wall

A walled matter does not appear anywhere for the people kept out: not in lists,
searches, the calendar, billing or trust. This applies to the owner too.

**To keep one person out:** on the **Ethical wall** card, choose **Keep out
or let in a person**. Choose the person,
**Deny (keep out)**, type a reason, and choose **Set access**.

**To let only named people in:** choose **Restrict this matter**. You are let in
first. Then use **Keep out or let in a person** to add each other person with
**Allow (let in)** and **Set access**. **Lift restriction** opens it to the firm
again, apart from anyone denied.

You cannot deny yourself, and a restricted matter must keep at least one person.

## Not available yet

- Choosing a practice area, subtype or state on the screen, or choosing a
  different existing client as primary.
- Printing a letter of engagement.
- Adding your own closing checks, and disposing of old files.
